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
## Low free memory (under `min_free_ram_mb`) counts like a low frame rate for as long as it lasts.
## At the "SAFETY_FLOOR" tier, nodes in the non-essential group are hidden, particles in the
## particles group are cut to 45%, and the 3D resolution drops to `safety_resolution_scale`.
## On a UHD screen (long edge of 2560 or more) the 3D resolution is scaled down at every tier.
## Nodes in the hero group keep finer detail longer (`hero_lod_bias`). When the GPU is driven
## through a modern graphics API (a RenderingDevice exists) the guard also turns on occlusion
## culling and, on ULTRA devices, multisample anti-aliasing. `shutdown()` undoes all of it.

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

@export_group("GPU features")
## Use what the graphics hardware offers: occlusion culling, MSAA on ULTRA devices and a
## sharper upscaler for the safety floor. Only takes effect with the Forward+ or Mobile
## renderers; the Compatibility renderer has none of them, so nothing changes there.
@export var use_gpu_features: bool = true
## Adaptive V-Sync keeps the display's refresh rate when the game is fast and tears instead of
## halving the frame rate when it is slow. Where the display does not support it, ordinary
## V-Sync is used. The previous mode is restored by `shutdown()`.
@export var use_adaptive_vsync: bool = true
## 3D resolution at the safety floor, and on UHD screens for ULTRA and for the other profiles
## (1.0 is full resolution).
@export var safety_resolution_scale: float = 0.65
@export var uhd_ultra_scale: float = 0.85
@export var uhd_other_scale: float = 0.75
## Free memory below this many MB counts as memory pressure.
@export var min_free_ram_mb: int = 900
## Lower values keep more detail on hero meshes (bosses). 1.0 is the engine default.
@export var hero_lod_bias: float = 0.7

@export_group("Optional Node Group Hooks")
@export var non_essential_group: StringName = &"fps_guard_non_essential"
@export var scalable_particles_group: StringName = &"fps_guard_particles"
@export var hero_group: StringName = &"fps_guard_hero"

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
## Hero meshes and the bias each had before the guard changed it.
var _hero_bias := {}
## True when the graphics hardware is driven through a modern API (a RenderingDevice exists).
var gpu_accelerated := false
## True when the screen is 2560 pixels or more along its long edge.
var is_uhd_display := false
var _previous_vsync := -1
var _previous_viewport := {}


func _ready() -> void:
	if get_viewport() == null:
		push_warning("MobileFPSGuard: no viewport found; the guard is idle.")
		return
	_previous_max_fps = Engine.max_fps
	_previous_threshold = get_viewport().mesh_lod_threshold
	if unlock_max_fps:
		Engine.max_fps = 0
	_detect_system_resources()
	_apply_gpu_features()
	_apply_vsync()
	_apply_hero_bias()
	is_active = true


## Reads this device's memory, processor count and GPU name and applies its profile.
## When the platform does not report its memory, the device is treated as mid range
## instead of low end.
func _detect_system_resources() -> void:
	var memory: Dictionary = OS.get_memory_info()
	var physical_bytes := int(memory.get("physical", -1))
	var physical_ram_mb := physical_bytes / (1024 * 1024) if physical_bytes > 0 else -1
	apply_profile(profile_for(physical_ram_mb, OS.get_processor_count(), RenderingServer.get_video_adapter_name(), OS.has_feature("mobile")))


## Which profile a device gets. `ram_mb` is -1 when unknown.
##   LOW   - legacy phones (an iPhone 8 or older, and anything with less than `mid_ram_mb` of
##           memory or a low-end GPU). The oldest phones the game supports. Starts at low detail
##           and may climb to "balanced" if the frame rate allows.
##   MID   - phones such as the Galaxy S10 and most tablets. Starts at balanced detail and may
##           climb to high detail.
##   ULTRA - high-memory tablets and PCs. Starts at high detail and may climb to ultra detail.
## PCs and tablets need only 4 cores for ULTRA; phones need `min_cpu_cores_for_ultra`.
func profile_for(ram_mb: int, cpu_cores: int, gpu: String, is_mobile: bool) -> String:
	var gpu_name := gpu.to_lower()
	var low_end_gpu := (
		"mali-g5" in gpu_name or "mali-g3" in gpu_name
		or "adreno 5" in gpu_name or "adreno 61" in gpu_name
		or "powervr" in gpu_name
	)
	if ram_mb < 0:
		return "LOW" if low_end_gpu else "MID"
	if low_end_gpu or ram_mb < mid_ram_mb:
		return "LOW"
	var needed_cores := min_cpu_cores_for_ultra if is_mobile else 4
	if ram_mb >= ultra_ram_mb and cpu_cores >= needed_cores:
		return "ULTRA"
	return "MID"


## Sets the starting threshold and the finest detail this profile may reach. Every profile
## starts one step more conservative than its best, so the first seconds do not stutter.
func apply_profile(profile: String) -> void:
	hardware_profile = profile
	match profile:
		"LOW":
			min_allowed_threshold = balanced_lod_threshold
			_set_threshold(2.5)
		"ULTRA":
			min_allowed_threshold = ultra_lod_threshold
			_set_threshold(high_lod_threshold)
		_:
			min_allowed_threshold = high_lod_threshold
			_set_threshold(balanced_lod_threshold)


func _process(delta: float) -> void:
	if not is_active:
		return
	_timer += delta
	if _timer < check_interval:
		return
	_timer = 0.0
	_apply_hero_bias()
	react_to_fps(Engine.get_frames_per_second(), is_memory_stressed())


## True when the system reports less free memory than `min_free_ram_mb`. Platforms that do
## not report free memory are never treated as stressed.
func is_memory_stressed() -> bool:
	var available := int(OS.get_memory_info().get("available", -1))
	return available > 0 and available / (1024 * 1024) < min_free_ram_mb


## Applies one frame-rate reading (see the rules at the top of this file). While memory is
## stressed the threshold only goes up, never down.
func react_to_fps(fps: float, memory_stressed := false) -> void:
	if fps <= 0.0:
		return
	if fps < min_fps_floor + 2.0 or memory_stressed:
		_set_threshold(minf(current_threshold + drop_step, max_lod_threshold))
	elif fps >= high_detail_fps:
		_set_threshold(maxf(current_threshold - recovery_step, min_allowed_threshold))


## Pauses the adjustments (a fixed graphics preset is in charge) and puts back what the guard
## had hidden or thinned. The viewport's current values are left for the preset to set.
func pause() -> void:
	is_active = false
	_restore_hooks()
	_restore_hero_bias()


## Resumes adjusting after `pause()`.
func resume() -> void:
	if get_viewport() != null:
		is_active = true


## Stops adjusting and puts back the frame cap, the LOD threshold and any nodes this guard changed.
func shutdown() -> void:
	is_active = false
	Engine.max_fps = _previous_max_fps
	var viewport := get_viewport()
	if viewport != null:
		viewport.mesh_lod_threshold = _previous_threshold
	_restore_hooks()
	_restore_hero_bias()
	_restore_gpu_features()
	if _previous_vsync >= 0:
		DisplayServer.window_set_vsync_mode(_previous_vsync)
		_previous_vsync = -1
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
		_apply_resolution()
		quality_tier_changed.emit(current_tier, current_threshold)


## Turns on what the graphics hardware offers and remembers the old settings. Does nothing
## without a RenderingDevice (the Compatibility renderer) or when `use_gpu_features` is false.
func _apply_gpu_features() -> void:
	gpu_accelerated = RenderingServer.get_rendering_device() != null
	var screen := DisplayServer.screen_get_size()
	is_uhd_display = maxi(screen.x, screen.y) >= 2560
	var viewport := get_viewport()
	if viewport == null or not use_gpu_features or not gpu_accelerated:
		return
	_previous_viewport = {
		"occlusion": viewport.use_occlusion_culling, "msaa": viewport.msaa_3d,
		"mode": viewport.scaling_3d_mode, "scale": viewport.scaling_3d_scale,
	}
	viewport.use_occlusion_culling = true
	_apply_resolution()


## Switches V-Sync to adaptive when asked to and supported, remembering the old mode.
func _apply_vsync() -> void:
	if not use_adaptive_vsync:
		return
	_previous_vsync = DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ADAPTIVE)
	if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_ADAPTIVE:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if _previous_vsync == DisplayServer.VSYNC_DISABLED else _previous_vsync)


## The upscaling mode this device can use, or -1 for none (no RenderingDevice).
## Apple devices use MetalFX spatial upscaling, PCs and tablets with a modern GPU use FSR 2,
## phones use the cheaper FSR 1.
func upscaler_mode(has_rendering_device: bool, is_mobile: bool, is_apple: bool, low_end_gpu: bool) -> int:
	if not has_rendering_device:
		return -1
	if is_apple:
		return Viewport.SCALING_3D_MODE_METALFX_SPATIAL
	if not is_mobile and not low_end_gpu:
		return Viewport.SCALING_3D_MODE_FSR2
	return Viewport.SCALING_3D_MODE_FSR


## The 3D resolution for the current tier: the safety scale at the safety floor, a reduced
## scale on UHD screens, otherwise full resolution.
func render_scale() -> float:
	if current_tier == "SAFETY_FLOOR":
		return safety_resolution_scale
	if is_uhd_display:
		return uhd_ultra_scale if hardware_profile == "ULTRA" else uhd_other_scale
	return 1.0


## Puts the viewport settings back as they were before `_apply_gpu_features`.
func _restore_gpu_features() -> void:
	var viewport := get_viewport()
	if viewport == null or _previous_viewport.is_empty():
		return
	viewport.use_occlusion_culling = _previous_viewport["occlusion"]
	viewport.msaa_3d = _previous_viewport["msaa"]
	viewport.scaling_3d_mode = _previous_viewport["mode"]
	viewport.scaling_3d_scale = _previous_viewport["scale"]
	_previous_viewport = {}


## Applies `render_scale()` with the best upscaler the device has. At full resolution the
## original mode is kept and ULTRA devices get MSAA; below full resolution MSAA is off because
## the upscaler does its own anti-aliasing. Does nothing unless the GPU features were applied.
func _apply_resolution() -> void:
	var viewport := get_viewport()
	if viewport == null or _previous_viewport.is_empty():
		return
	var scale := clampf(render_scale(), 0.5, 1.0)
	if is_equal_approx(scale, 1.0):
		viewport.scaling_3d_mode = _previous_viewport["mode"]
		viewport.scaling_3d_scale = _previous_viewport["scale"]
		var msaa_on := hardware_profile == "ULTRA"
		viewport.msaa_3d = (Viewport.MSAA_2X if OS.has_feature("mobile") else Viewport.MSAA_4X) if msaa_on else _previous_viewport["msaa"]
		return
	var low_end_gpu := hardware_profile == "LOW"
	var mode := upscaler_mode(true, OS.has_feature("mobile"), OS.get_name() in ["iOS", "macOS"], low_end_gpu)
	viewport.scaling_3d_mode = mode
	viewport.scaling_3d_scale = scale
	viewport.msaa_3d = Viewport.MSAA_DISABLED


## Gives every mesh in the hero group the finer LOD bias. Meshes are remembered so they can
## be restored; ones that were freed are forgotten.
func _apply_hero_bias() -> void:
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group(hero_group):
		if node is GeometryInstance3D and not _hero_bias.has(node):
			_hero_bias[node] = node.lod_bias
			node.lod_bias = hero_lod_bias
	for node in _hero_bias.keys():
		if not is_instance_valid(node):
			_hero_bias.erase(node)


func _restore_hero_bias() -> void:
	for node in _hero_bias:
		if is_instance_valid(node):
			node.lod_bias = _hero_bias[node]
	_hero_bias.clear()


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
