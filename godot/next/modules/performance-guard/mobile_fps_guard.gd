extends Node
## Keeps the frame rate playable by raising or lowering the viewport's mesh LOD threshold.
##
## A higher threshold makes the engine switch to simpler meshes sooner (less detail, faster).
## Every `check_interval` seconds the guard reads the frame rate:
##   - below `min_fps_floor` + 2: the threshold goes up by `drop_step` (capped at `max_lod_threshold`);
##   - at or above `high_detail_fps`: the threshold goes down by `recovery_step`, but never below
##     the lowest value this device is allowed (`min_allowed_threshold`, chosen from RAM, CPU
##     cores and GPU name at start);
##   - in between: nothing changes, so the setting does not flip back and forth.
## At the "SAFETY_FLOOR" tier, nodes in the non-essential group are hidden and particles in the
## particles group are cut to 45%. `shutdown()` undoes all of it.

## Emitted when the quality tier changes: "ULTRA", "HIGH", "BALANCED" or "SAFETY_FLOOR".
signal quality_tier_changed(new_tier: String, current_threshold: float)

@export_group("FPS Targets")
@export var min_fps_floor: float = 30.0
@export var high_detail_fps: float = 52.0
## When true the engine's frame cap is removed while the guard runs (the display's refresh
## rate still limits it when V-Sync is on). The previous cap is restored by `shutdown()`.
@export var unlock_max_fps: bool = true

@export_group("Mesh LOD Thresholds")
@export var ultra_lod_threshold: float = 0.25
@export var high_lod_threshold: float = 0.65
@export var balanced_lod_threshold: float = 1.25
@export var max_lod_threshold: float = 5.0

@export_group("Hardware Detection Baselines")
@export var ultra_ram_mb: int = 7500
@export var mid_ram_mb: int = 4500
@export var min_cpu_cores_for_ultra: int = 6

@export_group("Sampling & Reactivity")
@export var check_interval: float = 0.5
@export var drop_step: float = 0.65
@export var recovery_step: float = 0.12

@export_group("Optional Node Group Hooks")
@export var non_essential_group: StringName = &"fps_guard_non_essential"
@export var scalable_particles_group: StringName = &"fps_guard_particles"

var current_threshold: float = 1.0
var min_allowed_threshold: float = 0.25
var current_tier: String = "BALANCED"
var hardware_profile: String = "MID"
var is_active: bool = false

var _timer: float = 0.0
var _previous_max_fps := 0
var _previous_threshold := 1.0
## Nodes this guard hid or reduced, so only those are restored.
var _hidden: Array = []
var _reduced: Array = []


func _ready() -> void:
	if get_viewport() == null:
		push_warning("MobileFPSGuard: no viewport found; the guard is idle.")
		return
	_previous_max_fps = Engine.max_fps
	_previous_threshold = get_viewport().mesh_lod_threshold
	if unlock_max_fps:
		Engine.max_fps = 0
	_detect_system_resources()
	is_active = true


## Picks the starting threshold and the lowest allowed one from the device's hardware.
## When the platform does not report its memory, the device is treated as mid range
## instead of low end.
func _detect_system_resources() -> void:
	var memory: Dictionary = OS.get_memory_info()
	var physical_bytes := int(memory.get("physical", -1))
	var physical_ram_mb := physical_bytes / (1024 * 1024) if physical_bytes > 0 else mid_ram_mb
	var cpu_cores := OS.get_processor_count()
	var gpu_name := RenderingServer.get_video_adapter_name().to_lower()
	var low_end_gpu := (
		"mali-g5" in gpu_name or "mali-g3" in gpu_name
		or "adreno 5" in gpu_name or "adreno 61" in gpu_name
		or "powervr" in gpu_name
	)
	if low_end_gpu or physical_ram_mb < mid_ram_mb:
		hardware_profile = "LOW"
		min_allowed_threshold = balanced_lod_threshold
		_set_threshold(2.5)
	elif physical_ram_mb >= ultra_ram_mb and cpu_cores >= min_cpu_cores_for_ultra:
		hardware_profile = "ULTRA"
		min_allowed_threshold = ultra_lod_threshold
		_set_threshold(ultra_lod_threshold)
	else:
		hardware_profile = "MID"
		min_allowed_threshold = high_lod_threshold
		_set_threshold(high_lod_threshold)


func _process(delta: float) -> void:
	if not is_active:
		return
	_timer += delta
	if _timer < check_interval:
		return
	_timer = 0.0
	react_to_fps(Engine.get_frames_per_second())


## Applies one frame-rate reading (see the rules at the top of this file).
func react_to_fps(fps: float) -> void:
	if fps <= 0.0:
		return
	if fps < min_fps_floor + 2.0:
		_set_threshold(minf(current_threshold + drop_step, max_lod_threshold))
	elif fps >= high_detail_fps:
		_set_threshold(maxf(current_threshold - recovery_step, min_allowed_threshold))


## Stops adjusting and puts back the frame cap, the LOD threshold and any nodes this guard changed.
func shutdown() -> void:
	is_active = false
	Engine.max_fps = _previous_max_fps
	var viewport := get_viewport()
	if viewport != null:
		viewport.mesh_lod_threshold = _previous_threshold
	_restore_hooks()
	current_threshold = _previous_threshold


func _set_threshold(new_value: float) -> void:
	if is_equal_approx(current_threshold, new_value):
		return
	current_threshold = new_value
	var viewport := get_viewport()
	if viewport != null:
		viewport.mesh_lod_threshold = current_threshold
	_evaluate_quality_tier()


func _evaluate_quality_tier() -> void:
	var new_tier := "BALANCED"
	if current_threshold >= max_lod_threshold * 0.7:
		new_tier = "SAFETY_FLOOR"
	elif current_threshold <= ultra_lod_threshold * 1.4:
		new_tier = "ULTRA"
	elif current_threshold <= high_lod_threshold * 1.3:
		new_tier = "HIGH"
	if new_tier != current_tier:
		current_tier = new_tier
		_apply_group_hooks(current_tier == "SAFETY_FLOOR")
		quality_tier_changed.emit(current_tier, current_threshold)


## At the safety floor hides non-essential nodes and thins particles; otherwise restores them.
func _apply_group_hooks(safety: bool) -> void:
	var tree := get_tree()
	if tree == null:
		return
	if not safety:
		_restore_hooks()
		return
	for node in tree.get_nodes_in_group(non_essential_group):
		if node is Node3D and node.visible:
			node.visible = false
			_hidden.append(node)
	for node in tree.get_nodes_in_group(scalable_particles_group):
		if node is GPUParticles3D and node.amount_ratio == 1.0:
			node.amount_ratio = 0.45
			_reduced.append(node)


## Puts back only the nodes this guard changed (nodes freed meanwhile are skipped).
func _restore_hooks() -> void:
	for node in _hidden:
		if is_instance_valid(node):
			node.visible = true
	for node in _reduced:
		if is_instance_valid(node):
			node.amount_ratio = 1.0
	_hidden.clear()
	_reduced.clear()
