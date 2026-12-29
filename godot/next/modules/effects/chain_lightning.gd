extends "res://modules/effects/vfx.gd"
## Chain Lightning (Sorcerer): a bolt from the caster's hand that leaps from enemy to enemy.
## Five levels, each plainly stronger (see LEVELS): Jolt, a thin blue bolt reaching two targets;
## Arc, cyan, three; Fork, violet, thicker, with static clinging to each target; Conduit, gold,
## four, each hit throwing a ring; Overload, white-gold, five, then every target bursts at once.
##
## The server picks the targets. Add it to the world, then call cast(from, targets, level) with
## the caster's hand and each target's chest, in the order the bolt reaches them; it draws as many
## as the level reaches and frees itself when it has faded.

## Per level: colour, bolt width, how many targets it reaches, sparks a hit, static clinging to the
## targets, a ring at each target's feet, the final burst, and how long the whole effect lasts.
const LEVELS := {
	1: {"name": "Jolt", "glow": Color(0.35, 0.62, 1.0), "width": 0.16, "reach": 2, "sparks": 16, "cling": 0.0,
		"rings": false, "burst": false, "life": 1.1},
	2: {"name": "Arc", "glow": Color(0.3, 0.85, 1.0), "width": 0.2, "reach": 3, "sparks": 24, "cling": 0.0,
		"rings": false, "burst": false, "life": 1.3},
	3: {"name": "Fork", "glow": Color(0.66, 0.42, 1.0), "width": 0.25, "reach": 3, "sparks": 34, "cling": 0.6,
		"rings": false, "burst": false, "life": 1.5},
	4: {"name": "Conduit", "glow": Color(1.0, 0.82, 0.35), "width": 0.3, "reach": 4, "sparks": 46, "cling": 0.8,
		"rings": true, "burst": false, "life": 1.8},
	5: {"name": "Overload", "glow": Color(1.0, 0.93, 0.7), "width": 0.36, "reach": 5, "sparks": 60, "cling": 1.0,
		"rings": true, "burst": true, "life": 2.2},
}
## Seconds between leaps, how long each bolt shows, and how often it is redrawn.
const HOP_S := 0.09
const SHOW_S := 0.3
const REDRAW_HZ := 30.0
## The final burst goes off this long after the last leap.
const BURST_DELAY_S := 0.15
## How far below each target's chest its feet are.
const CHEST_M := 1.1

## Every point the bolt passes: the hand, then each target reached.
var _points: Array[Vector3] = []
var _paths: Array[PackedVector3Array] = []
var _bolts: MeshInstance3D
var _sparks: Array[CPUParticles3D] = []
var _bursts: Array[CPUParticles3D] = []
var _waves: Array[MeshInstance3D] = []
var _domes: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _reached := 0
var _burst_done := false


## Sends the bolt from `from` (the caster's hand) through `targets` (each target's chest, in
## order) at `level` 1-5; `tint` overrides the colour.
func cast(from: Vector3, targets: Array, level := 1, tint := Color(0, 0, 0, 0)) -> void:
	_begin(LEVELS, level, from, tint)
	_points.append(from)
	for target: Vector3 in targets.slice(0, int(spec["reach"])):
		_points.append(target)
	_bolts = _mesh_node()
	for i in range(1, _points.size()):
		var at := _points[i]
		_paths.append(PackedVector3Array())
		_sparks.append(_spark_burst(at, spec["sparks"], 0.7, color.lerp(CORE, 0.6)))
		if spec["rings"]:
			var wave := _flat(at - Vector3.UP * CHEST_M, 4.0, _ring_material(color), 0.03)
			wave.visible = false
			_waves.append(wave)
		if spec["burst"]:
			_bursts.append(_spark_burst(at, 50, 1.1, color.lerp(CORE, 0.6)))
			var dome := _ball(at, 1.0, _shell_material(color, true, 1.4), 16)
			dome.visible = false
			_domes.append(dome)
	_light = OmniLight3D.new()
	_light.light_color = color.lerp(CORE, 0.3)
	_light.omni_range = 6.0
	add_child(_light)


func _process(delta: float) -> void:
	if _bolts == null:
		return
	_age += delta
	var mesh := ImmediateMesh.new()
	var redraw := int(_age * REDRAW_HZ) != int((_age - delta) * REDRAW_HZ)
	var width: float = spec["width"]
	for i in _paths.size():
		var t := _age - HOP_S * i
		if t < 0.0:
			continue
		if i >= _reached:
			_reached = i + 1
			_sparks[i].emitting = true
			_light.position = _points[i + 1]
		if t > SHOW_S:
			continue
		if _paths[i].is_empty() or redraw:
			_paths[i] = _jagged(_points[i], _points[i + 1], 6, 0.6 + 0.14 * _points[i].distance_to(_points[i + 1]))
		_bolt(mesh, _paths[i], width, 1.0 - t / SHOW_S, false)
	_cling(mesh)
	_draw_rings()
	_draw_burst()
	_bolts.mesh = mesh if mesh.get_surface_count() > 0 else null
	var since_hop := _age - HOP_S * maxi(_reached - 1, 0)
	_light.light_energy = (3.0 + 14.0 * width) * _fade(since_hop, 0.0, 0.2)
	_shake(0.15 * width * _fade(since_hop, 0.0, 0.15))
	if _age > float(spec["life"]):
		queue_free()


## Static clinging to every target already struck, fading over its time.
func _cling(mesh: ImmediateMesh) -> void:
	var cling: float = spec["cling"]
	if cling <= 0.0:
		return
	for i in _reached:
		var t := _age - HOP_S * i
		if t > cling or _rng.randf() > 0.6:
			continue
		var at := _points[i + 1] + Vector3.UP * _rng.randf_range(-0.7, 0.4)
		_add_arcs(mesh, at, _rng.randf_range(0.25, 0.45), 2, _fade(t, 0.0, cling))


func _draw_rings() -> void:
	for i in _waves.size():
		var spread := clampf((_age - HOP_S * i) / 0.45, 0.0, 1.0)
		var wave := _waves[i]
		wave.visible = spread > 0.0 and spread < 1.0
		var mat := wave.material_override as ShaderMaterial
		mat.set_shader_parameter("radius", (1.0 - pow(1.0 - spread, 2.0)) / 1.1)
		mat.set_shader_parameter("fade", 1.0 - spread)
		mat.set_shader_parameter("time", _age + i)
		mat.set_shader_parameter("width", 0.07)


## Overload: once the bolt has reached its last target, every target bursts with light together.
func _draw_burst() -> void:
	if _domes.is_empty():
		return
	var t := _age - HOP_S * (_paths.size() - 1) - SHOW_S * 0.5 - BURST_DELAY_S
	if t < 0.0:
		return
	if not _burst_done:
		_burst_done = true
		for burst in _bursts:
			burst.emitting = true
	var swell := clampf(t / 0.4, 0.0, 1.0)
	for dome in _domes:
		dome.visible = swell < 1.0
		dome.scale = Vector3.ONE * (0.4 + 1.8 * (1.0 - pow(1.0 - swell, 3.0)))
		(dome.material_override as ShaderMaterial).set_shader_parameter("fade", 1.0 - swell)
	_dim_sun(0.35 * (1.0 - swell))
