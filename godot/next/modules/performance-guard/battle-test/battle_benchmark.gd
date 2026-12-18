extends Node
## A repeatable battle for measuring how a device copes with each graphics mode.
##
## Builds a temporary arena: a very dense boss (about 130,000 triangles) with particle bursts,
## a ring of 24 dense enemies circling it, a sun with shadows and 40 background props.
## It then plays the same fight for `seconds_per_mode` seconds in each mode in `modes` (by default
## Battery saver, Low, Medium, High, Ultra and Auto) and records, per mode, the average frame
## rate, the 1% low (the frame rate of the slowest 1% of frames) and the lowest frame rate. The first `warmup_seconds` of
## each mode are not counted, so switching cost does not distort the numbers.
## When it ends it shows the table, writes it to user://battle_test.txt with the device details,
## restores the player's graphics choices and the previous camera, and emits `finished`.

const GraphicsSettings = preload("res://modules/performance-guard/graphics_settings.gd")
const MODES: Array[String] = ["battery", "low", "medium", "high", "ultra", "auto"]
const REPORT_PATH := "user://battle_test.txt"

signal finished(results: Array)

var seconds_per_mode := 8.0
var warmup_seconds := 1.5
## One entry per finished mode: {"mode", "frames", "average", "one_percent_low", "lowest"}.
var results: Array = []
var running := false
## The modes to play, in order. The battle-test part sets this to the modes the running parts offer.
var modes: Array = MODES.duplicate()
## The device profile shown in the report; empty when unknown.
var device_profile := ""
## Gives a dense mesh lower-detail versions; returns false when it cannot. Unset means the
## meshes keep full detail.
var build_lods: Callable
## Chooses a mode (preset id) and fills in its values; returns false when it cannot. Unset means
## only the preset id is changed.
var choose_preset: Callable

var _settings
var _apply_mode: Callable
var _saved := {}
var _mode_index := 0
var _mode_time := 0.0
var _samples: PackedFloat32Array = PackedFloat32Array()
var _arena: Node3D
var _camera: Camera3D
var _previous_camera: Camera3D
var _layer: CanvasLayer
var _label: Label
var _orbiters: Array = []
var _boss: MeshInstance3D
var _clock := 0.0


## Starts the test. `settings` is the player's GraphicsSettings (restored at the end) and
## `apply_mode` is called after each mode is chosen so the game applies it.
func start(settings, apply_mode: Callable, with_scene := true) -> void:
	if running:
		return
	_settings = settings
	_apply_mode = apply_mode
	_saved = settings.snapshot()
	results = []
	_mode_index = 0
	running = true
	if modes.is_empty():
		_finish()
		return
	if with_scene:
		_build_scene()
	_enter_mode()


## Advances the test by one frame of `delta` seconds. Called every frame while running;
## tests call it directly with chosen frame times.
func step(delta: float) -> void:
	if not running:
		return
	_clock += delta
	_mode_time += delta
	if _mode_time > warmup_seconds and delta > 0.0:
		_samples.append(delta)
	_move_arena()
	if _label != null:
		_label.text = "BATTLE TEST  %s  %d/%d\n%d FPS" % [_mode_name(), _mode_index + 1, modes.size(), roundi(1.0 / maxf(delta, 0.0001))]
	if _mode_time >= warmup_seconds + seconds_per_mode:
		results.append(summarize(modes[_mode_index], _samples))
		_mode_index += 1
		if _mode_index >= modes.size():
			_finish()
		else:
			_enter_mode()


func _process(delta: float) -> void:
	step(delta)


## Frame statistics for one mode from the recorded frame times (seconds).
static func summarize(mode: String, frame_times: PackedFloat32Array) -> Dictionary:
	if frame_times.is_empty():
		return {"mode": mode, "frames": 0, "average": 0.0, "one_percent_low": 0.0, "lowest": 0.0}
	var sorted := frame_times.duplicate()
	sorted.sort()
	var total := 0.0
	for time in sorted:
		total += time
	var worst_index := mini(sorted.size() - 1, int(floor(sorted.size() * 0.99)))
	return {
		"mode": mode,
		"frames": sorted.size(),
		"average": sorted.size() / total,
		"one_percent_low": 1.0 / sorted[worst_index],
		"lowest": 1.0 / sorted[sorted.size() - 1],
	}


func _mode_name() -> String:
	return GraphicsSettings.PRESET_LABELS[modes[_mode_index]]


func _enter_mode() -> void:
	_mode_time = 0.0
	_samples = PackedFloat32Array()
	var id: String = modes[_mode_index]
	if choose_preset.is_valid():
		choose_preset.call(id)
	else:
		_settings.preset = id
	_apply_mode.call()


## Table of the results, one line per mode, with the device details first.
func report_text() -> String:
	var lines: Array = []
	lines.append("%s | %s | %s | %d MB RAM" % [OS.get_name(), OS.get_model_name(), RenderingServer.get_video_adapter_name(), int(OS.get_memory_info().get("physical", 0)) / (1024 * 1024)])
	lines.append("Renderer: %s | Device profile: %s | seconds per mode: %.0f" % [RenderingServer.get_current_rendering_method(), device_profile if not device_profile.is_empty() else "unknown", seconds_per_mode])
	lines.append("Mode            avg   1% low   lowest")
	for entry in results:
		lines.append("%-14s %4d   %6d   %6d" % [GraphicsSettings.PRESET_LABELS[entry["mode"]], roundi(entry["average"]), roundi(entry["one_percent_low"]), roundi(entry["lowest"])])
	return "\n".join(lines)


func _finish() -> void:
	running = false
	_settings.restore(_saved)
	_apply_mode.call()
	var report := report_text()
	var file := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(report)
		file.close()
	if _label != null:
		_label.text = report + "\n\nSaved to " + ProjectSettings.globalize_path(REPORT_PATH)
		var close := Button.new()
		close.text = "CLOSE"
		close.pressed.connect(close_test)
		close.position = Vector2(20, 330)
		_layer.add_child(close)
	if _arena != null:
		_arena.queue_free()
		_arena = null
	if _previous_camera != null and is_instance_valid(_previous_camera):
		_previous_camera.make_current()
	finished.emit(results)
	if _layer == null:
		queue_free()


## Removes the results screen.
func close_test() -> void:
	if _layer != null:
		_layer.queue_free()
		_layer = null
	queue_free()


func _build_scene() -> void:
	_previous_camera = get_viewport().get_camera_3d()
	_arena = Node3D.new()
	_arena.name = "BattleArena"
	add_child(_arena)
	_camera = Camera3D.new()
	_camera.position = Vector3(0, 12, 22)
	_arena.add_child(_camera)
	_camera.look_at_from_position(_camera.position, Vector3(0, 3, 0))
	_camera.make_current()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	sun.add_to_group("graphics_sun")
	_arena.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 120)
	ground.mesh = plane
	_arena.add_child(ground)
	_boss = _dense_sphere(360, 180, Color("#8a2f2f"))
	_boss.scale = Vector3.ONE * 5.0
	_boss.position = Vector3(0, 5, 0)
	_boss.add_to_group("fps_guard_hero")
	_arena.add_child(_boss)
	for index in 24:
		var enemy := _dense_sphere(96, 48, Color("#3f5f8a"))
		enemy.scale = Vector3.ONE * 1.2
		_arena.add_child(enemy)
		_orbiters.append(enemy)
	for index in 40:
		var prop := MeshInstance3D.new()
		prop.mesh = BoxMesh.new()
		prop.position = Vector3(randf_range(-40, 40), 0.5, randf_range(-40, 20))
		prop.add_to_group("fps_guard_non_essential")
		_arena.add_child(prop)
	for side in [-1.0, 1.0]:
		_arena.add_child(_particles(Vector3(side * 4.0, 7, 3)))
	_layer = CanvasLayer.new()
	_layer.layer = 100
	_label = Label.new()
	_label.position = Vector2(20, 20)
	_label.add_theme_font_size_override("font_size", 20)
	_layer.add_child(_label)
	add_child(_layer)


## A sphere (with LODs when `build_lods` is set) built from the given segment counts (radial x rings/2 x 2 triangles).
func _dense_sphere(radial: int, rings: int, colour: Color) -> MeshInstance3D:
	var primitive := SphereMesh.new()
	primitive.radial_segments = radial
	primitive.rings = rings
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, primitive.get_mesh_arrays())
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	if build_lods.is_valid():
		build_lods.call(instance)
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	instance.material_override = material
	return instance


func _particles(position: Vector3) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0, 1, 0)
	process.spread = 60.0
	process.initial_velocity_min = 3.0
	process.initial_velocity_max = 8.0
	process.gravity = Vector3(0, -6, 0)
	particles.process_material = process
	particles.draw_pass_1 = SphereMesh.new()
	particles.amount = 600
	particles.lifetime = 1.6
	particles.position = position
	particles.add_to_group("fps_guard_particles")
	return particles


## Moves the enemies in a circle around the boss and makes the boss bob, the same every run.
func _move_arena() -> void:
	if _boss == null:
		return
	_boss.position.y = 5.0 + sin(_clock * 1.5) * 0.4
	for index in _orbiters.size():
		var angle := _clock * 0.6 + TAU * index / _orbiters.size()
		var radius := 12.0 + 3.0 * sin(_clock * 0.9 + index)
		_orbiters[index].position = Vector3(cos(angle) * radius, 1.2, sin(angle) * radius)
