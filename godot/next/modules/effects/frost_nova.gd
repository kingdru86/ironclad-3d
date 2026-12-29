extends "res://modules/effects/vfx.gd"
## Frost Nova (Sorcerer): a ring of ice bursting out from the caster, frost racing across the
## ground and spikes of ice punching up behind it, then shattering. Five levels, each plainly
## stronger (see LEVELS): Chill, a small pale ring of spikes; Frostbite, wider and taller; Glacier,
## deep blue with a second row of spikes; Permafrost, teal, a third row and freezing mist that
## lingers; Absolute Zero, silver-white with a crown of great crystals round the caster, a
## blizzard swirling and a shimmer of aurora.
##
## Add it to the world, then call cast(at, level) with the caster's feet. It frees itself.

## Per level: colour, radius, spikes per row and rows, spike size, mist puffs, how long the ice
## holds before it shatters, the crown, blizzard, aurora, and how long the whole effect lasts.
const LEVELS := {
	1: {"name": "Chill", "glow": Color(0.7, 0.92, 1.0), "radius": 3.0, "spikes": 8, "rows": 1, "size": 1.25,
		"mist": 12, "hold": 0.6, "crown": false, "blizzard": false, "aurora": false, "life": 1.8},
	2: {"name": "Frostbite", "glow": Color(0.5, 0.82, 1.0), "radius": 4.0, "spikes": 12, "rows": 1, "size": 1.5,
		"mist": 22, "hold": 0.8, "crown": false, "blizzard": false, "aurora": false, "life": 2.1},
	3: {"name": "Glacier", "glow": Color(0.3, 0.58, 1.0), "radius": 5.0, "spikes": 14, "rows": 2, "size": 1.8,
		"mist": 34, "hold": 1.0, "crown": false, "blizzard": false, "aurora": false, "life": 2.5},
	4: {"name": "Permafrost", "glow": Color(0.3, 0.9, 0.9), "radius": 6.5, "spikes": 16, "rows": 3, "size": 2.1,
		"mist": 50, "hold": 1.3, "crown": false, "blizzard": true, "aurora": false, "life": 3.0},
	5: {"name": "Absolute Zero", "glow": Color(0.86, 0.9, 1.0), "radius": 8.0, "spikes": 20, "rows": 3,
		"size": 2.5, "mist": 70, "hold": 1.6, "crown": true, "blizzard": true, "aurora": true, "life": 3.6},
}
## The frost races out this fast (metres a second); each spike grows in this long once it arrives.
const SPREAD_MPS := 16.0
const GROW_S := 0.12
const CROWN_SPIKES := 6

static var _ice: Shader
static var _frost: Shader

var _at := Vector3.ZERO
var _wave: MeshInstance3D
var _ground: MeshInstance3D
var _aurora: MeshInstance3D
var _flash: OmniLight3D
var _mist: CPUParticles3D
var _blizzard: CPUParticles3D
var _shards: CPUParticles3D
## Each spike: [node, distance from the caster, full height, tilt basis].
var _spikes: Array = []
var _shattered := false


## Bursts the nova from `at` (the caster's feet) at `level` 1-5; `tint` overrides the colour.
func cast(at: Vector3, level := 1, tint := Color(0, 0, 0, 0)) -> void:
	_begin(LEVELS, level, at, tint)
	_at = at
	var radius: float = spec["radius"]
	_ground = _flat(at, radius * 2.3, _frost_material(), 0.025)
	_wave = _flat(at, radius * 2.4, _ring_material(color.lerp(CORE, 0.3), 0.2), 0.035)
	var size: float = spec["size"]
	var rows: int = spec["rows"]
	for row in rows:
		var reach := radius * (1.0 - 0.28 * row)
		var count := int(spec["spikes"]) - 3 * row
		for i in count:
			var a := TAU * (i + 0.5 * row + _rng.randf_range(-0.2, 0.2)) / count
			var d := reach * _rng.randf_range(0.82, 1.0)
			_add_spike(at + Vector3(cos(a), 0, sin(a)) * d, d, size * _rng.randf_range(0.7, 1.15) * (1.0 - 0.15 * row), a, 0.45)
	if spec["crown"]:
		for i in CROWN_SPIKES:
			var a := TAU * i / CROWN_SPIKES
			_add_spike(at + Vector3(cos(a), 0, sin(a)) * 1.3, 0.0, size * 1.9, a, 0.25)
	_mist = _puffs(at + Vector3.UP * 0.3, spec["mist"], 1.4, _mist_ramp())
	_mist.direction = Vector3(1, 0.1, 0)
	_mist.spread = 180.0
	_mist.flatness = 0.85
	_mist.initial_velocity_min = radius * 1.4
	_mist.initial_velocity_max = radius * 2.0
	_mist.damping_min = radius * 1.2
	_mist.damping_max = radius * 1.6
	_mist.scale_amount_min = 0.8
	_mist.scale_amount_max = 1.6
	_mist.emitting = true
	_shards = _spark_burst(at + Vector3.UP * 0.5, 30 + 12 * level, 1.0, color.lerp(CORE, 0.5))
	_shards.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_shards.emission_ring_axis = Vector3.UP
	_shards.emission_ring_radius = radius * 0.8
	_shards.emission_ring_inner_radius = radius * 0.3
	_shards.emission_ring_height = 0.5
	if spec["blizzard"]:
		_blizzard = _puffs(at + Vector3.UP * 1.0, 60 + 20 * level, 1.2, _mist_ramp())
		_blizzard.one_shot = false
		_blizzard.explosiveness = 0.0
		_blizzard.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		_blizzard.emission_ring_axis = Vector3.UP
		_blizzard.emission_ring_radius = radius * 0.75
		_blizzard.emission_ring_inner_radius = 0.5
		_blizzard.emission_ring_height = 2.5
		_blizzard.tangential_accel_min = 6.0
		_blizzard.tangential_accel_max = 10.0
		_blizzard.radial_accel_min = -2.0
		_blizzard.radial_accel_max = -1.0
		_blizzard.gravity = Vector3(0, -0.5, 0)
		_blizzard.scale_amount_min = 0.25
		_blizzard.scale_amount_max = 0.6
		_blizzard.emitting = true
	if spec["aurora"]:
		_aurora = _ball(at, radius * 0.9, _shell_material(Color(0.55, 0.45, 1.0), true, 0.4))
		_aurora.scale = Vector3(1.0, 0.45, 1.0)
	_flash = OmniLight3D.new()
	_flash.light_color = color
	_flash.omni_range = radius * 2.0
	_flash.position = at + Vector3.UP
	add_child(_flash)


## A spike of ice at `where`, `distance` from the caster, leaning outward by `lean` radians.
func _add_spike(where: Vector3, distance: float, height: float, angle: float, lean: float) -> void:
	var spike := CylinderMesh.new()
	spike.top_radius = 0.0
	spike.bottom_radius = height * 0.2
	spike.height = height
	spike.radial_segments = 6
	spike.rings = 1
	spike.cap_top = false
	var node := _mesh_node()
	node.mesh = spike
	node.material_override = _ice_material()
	var outward := Vector3(cos(angle), 0, sin(angle))
	var tilt := Basis(outward.cross(Vector3.UP).normalized(), -lean * _rng.randf_range(0.6, 1.3))
	tilt = tilt * Basis(Vector3.UP, _rng.randf() * TAU)
	node.position = where
	node.scale = Vector3.ZERO
	_spikes.append([node, distance, height, tilt])


func _process(delta: float) -> void:
	if _ground == null:
		return
	_age += delta
	var radius: float = spec["radius"]
	var front := clampf(_age * SPREAD_MPS / radius, 0.0, 1.0)
	var hold: float = float(spec["hold"]) + radius / SPREAD_MPS
	var melt := _fade(_age, hold + 0.35, 0.9)
	var wave := _wave.material_override as ShaderMaterial
	wave.set_shader_parameter("radius", front / 1.2)
	wave.set_shader_parameter("fade", _fade(front, 0.6, 0.4))
	wave.set_shader_parameter("width", 0.07)
	wave.set_shader_parameter("time", _age)
	var frost := _ground.material_override as ShaderMaterial
	frost.set_shader_parameter("spread", front / 1.15)
	frost.set_shader_parameter("fade", melt)
	for s: Array in _spikes:
		_draw_spike(s, hold)
	if not _shattered and _age > hold:
		_shattered = true
		_shards.emitting = true
		if _blizzard != null:
			_blizzard.emitting = false
	_flash.light_energy = 6.0 * _fade(_age, 0.0, 0.3) + 1.5 * melt
	if _aurora != null:
		(_aurora.material_override as ShaderMaterial).set_shader_parameter("fade", clampf(_age / 0.3, 0.0, 1.0) * melt)
		_aurora.rotation.y = _age * 0.6
	_shake(0.08 * float(spec["rows"]) * _fade(_age, 0.0, 0.25))
	if _age > float(spec["life"]):
		queue_free()


## One spike: it punches up as the frost reaches it, holds, then breaks off and sinks away.
func _draw_spike(s: Array, hold: float) -> void:
	var node: MeshInstance3D = s[0]
	var start: float = float(s[1]) / SPREAD_MPS
	var height: float = s[2]
	var grow := clampf((_age - start) / GROW_S, 0.0, 1.0)
	var overshoot := 1.0 + 0.25 * sin(grow * PI)
	var gone := clampf((_age - hold - 0.05 * float(s[1])) / 0.25, 0.0, 1.0)
	var size := grow * overshoot * (1.0 - gone)
	node.visible = size > 0.01
	node.basis = (s[3] as Basis).scaled(Vector3(size, size, size))
	node.position.y = _at.y + height * 0.5 * size - 0.15


## Ice: pale and see-through where it faces you, bright at its edges, with a glint across it.
func _ice_material() -> ShaderMaterial:
	if _ice == null:
		_ice = Shader.new()
		_ice.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_opaque, fog_disabled;
uniform vec3 tint : source_color;
void fragment() {
	float facing = abs(dot(NORMAL, VIEW));
	float rim = pow(1.0 - facing, 2.0);
	float glint = smoothstep(0.92, 1.0, sin((UV.y * 6.0 + UV.x * 3.0) * 3.14159) * 0.5 + 0.5);
	ALBEDO = mix(tint * 0.6, vec3(1.0), rim * 0.6 + glint * 0.5);
	ALPHA = clamp(0.7 + rim * 0.3, 0.0, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = _ice
	m.set_shader_parameter("tint", color)
	return m


## Frost on the ground: crystals in cells, spreading out to "spread" (0-1 of the square) and
## melting with "fade".
func _frost_material() -> ShaderMaterial:
	if _frost == null:
		_frost = Shader.new()
		_frost.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
uniform float spread = 0.0;
uniform float fade = 1.0;
vec2 hash2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// Cell edges (the nearest two seeds almost equally near) read as ice crystals.
	vec2 g = p * 9.0;
	vec2 cell = floor(g);
	float near = 9.0, second = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			float d = length(cell + o + hash2(cell + o) - g);
			if (d < near) { second = near; near = d; } else if (d < second) { second = d; }
		}
	}
	float crystal = 1.0 - smoothstep(0.0, 0.12, second - near);
	float inside = 1.0 - smoothstep(spread - 0.06, spread, r);
	float edge = 1.0 - smoothstep(0.0, 0.05, abs(r - spread));
	ALBEDO = mix(tint * 0.85, vec3(1.0), crystal * 0.7 + edge * 0.5);
	ALPHA = clamp(inside * (0.3 + 0.45 * crystal) * (1.0 - 0.45 * r) + edge * 0.5 * inside, 0.0, 1.0) * fade;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _frost
	m.set_shader_parameter("tint", color)
	return m


## Mist and snow: white, tinted by the level, fading out.
func _mist_ramp() -> Gradient:
	var c := color.lerp(CORE, 0.65)
	return _ramp([[0.0, Color(c.r, c.g, c.b, 0.0)], [0.15, Color(c.r, c.g, c.b, 0.6)], [1.0, Color(c.r, c.g, c.b, 0.0)]])
