extends "res://modules/effects/vfx.gd"
## Fireball (Sorcerer): a blazing orb thrown from the caster's hand that bursts on the target.
## Five levels, each plainly stronger (see LEVELS): Ember, a small orange orb and a short burst;
## Blaze, a bigger orb with a trail of embers and a wider blast; Inferno, crimson, leaving the
## ground burning; Azure, blue fire with a column of flame rising from the blast; Sunfire, a
## white-gold sun that bursts, then sets off three more blasts round the target.
##
## Add it to the world, then call cast(from, to, level). It frees itself when it has faded.

## Per level: core and outer colour, orb size, flight speed, trail, blast radius, rings (each
## [radius m, delay s]), fire and smoke puffs, sparks, scorch, sun dim, camera shake, how long the
## ground burns, the column, extra blasts round the target, and how long the whole effect lasts.
const LEVELS := {
	1: {"name": "Ember", "core": Color(1.0, 0.92, 0.6), "glow": Color(1.0, 0.5, 0.12), "orb": 0.3,
		"speed": 20.0, "trail": 24, "blast": 1.8, "rings": [[2.5, 0.0]], "fire": 18, "smoke": 8, "sparks": 24,
		"scorch": 2.0, "dim": 0.0, "shake": 0.0, "burn": 0.0, "column": false, "extra": 0, "life": 1.6},
	2: {"name": "Blaze", "core": Color(1.0, 0.85, 0.45), "glow": Color(1.0, 0.38, 0.08), "orb": 0.42,
		"speed": 21.0, "trail": 48, "blast": 2.6, "rings": [[3.8, 0.0]], "fire": 32, "smoke": 14, "sparks": 50,
		"scorch": 2.8, "dim": 0.1, "shake": 0.06, "burn": 0.0, "column": false, "extra": 0, "life": 1.9},
	3: {"name": "Inferno", "core": Color(1.0, 0.7, 0.35), "glow": Color(0.92, 0.12, 0.08), "orb": 0.52,
		"speed": 22.0, "trail": 70, "blast": 3.4, "rings": [[5.0, 0.0], [3.0, 0.12]], "fire": 48, "smoke": 22,
		"sparks": 80, "scorch": 3.6, "dim": 0.2, "shake": 0.12, "burn": 1.6, "column": false, "extra": 0, "life": 2.6},
	4: {"name": "Azure", "core": Color(0.85, 0.97, 1.0), "glow": Color(0.2, 0.5, 1.0), "orb": 0.6,
		"speed": 24.0, "trail": 90, "blast": 4.0, "rings": [[6.5, 0.0], [4.0, 0.12]], "fire": 64, "smoke": 26,
		"sparks": 120, "scorch": 4.4, "dim": 0.3, "shake": 0.2, "burn": 2.0, "column": true, "extra": 0, "life": 3.0},
	5: {"name": "Sunfire", "core": Color(1.0, 1.0, 0.92), "glow": Color(1.0, 0.75, 0.3), "orb": 0.75,
		"speed": 25.0, "trail": 120, "blast": 5.0, "rings": [[8.5, 0.0], [6.0, 0.12], [8.5, 0.4]], "fire": 90,
		"smoke": 34, "sparks": 180, "scorch": 5.4, "dim": 0.45, "shake": 0.32, "burn": 2.4, "column": true,
		"extra": 3, "life": 3.6},
}
## Seconds the blast takes to swell to full size, and to burn away after.
## How far above the target's feet `to` is (its chest).
const CHEST_M := 1.1
const SWELL_S := 0.16
const FADE_S := 0.3
## The extra blasts round the target (Sunfire) go off this long after the first, spread this far.
const EXTRA_DELAY_S := 0.28
const EXTRA_SPREAD_M := 3.2

static var _fire: Shader

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _flight := 0.0
var _orb: MeshInstance3D
var _halo: MeshInstance3D
var _trail: CPUParticles3D
var _light: OmniLight3D
## Each blast: [time after impact, where, radius, ball, fire puffs, smoke puffs, sparks, started].
var _blasts: Array = []
var _waves: Array[MeshInstance3D] = []
var _scorch: MeshInstance3D
var _burning: CPUParticles3D
var _column: MeshInstance3D
var _column_fire: CPUParticles3D
var _hit := false


## Throws the fireball from `from` (the caster's hand) to `to` (the target's chest) at `level`
## 1-5; `tint` overrides the outer colour.
func cast(from: Vector3, to: Vector3, level := 1, tint := Color(0, 0, 0, 0)) -> void:
	_begin(LEVELS, level, to, tint)
	_from = from
	_to = to
	_flight = from.distance_to(to) / float(spec["speed"])
	var orb_size: float = spec["orb"]
	_orb = _ball(from, orb_size, _fire_material())
	_halo = _ball(from, orb_size * 1.7, _shell_material(color, true, 1.2), 16)
	(_halo.material_override as ShaderMaterial).set_shader_parameter("fade", 1.0)
	_trail = _puffs(from, spec["trail"], 0.45, _fire_ramp())
	_trail.one_shot = false
	_trail.explosiveness = 0.0
	_trail.local_coords = false
	_trail.emitting = true
	_trail.gravity = Vector3(0, 2.5, 0)
	_trail.spread = 180.0
	_trail.initial_velocity_min = 0.2
	_trail.initial_velocity_max = 0.8
	_trail.scale_amount_min = orb_size * 1.6
	_trail.scale_amount_max = orb_size * 2.6
	_trail.scale_amount_curve = _shrink_curve()
	_light = OmniLight3D.new()
	_light.light_color = color
	_light.light_energy = 2.0 + 1.5 * level
	_light.omni_range = 4.0 + level
	_light.position = from
	add_child(_light)
	var ground := to - Vector3.UP * CHEST_M
	_scorch = _flat(ground, spec["scorch"], _scorch_material(), 0.02)
	_scorch.visible = false
	for ring: Array in spec["rings"]:
		var wave := _flat(ground, float(ring[0]) * 2.2, _ring_material(color, 0.0), 0.03 + 0.005 * _waves.size())
		wave.visible = false
		_waves.append(wave)
	_add_blast(0.0, to, spec["blast"], 1.0)
	for i in int(spec["extra"]):
		var a := TAU * (i + _rng.randf() * 0.4) / float(spec["extra"])
		_add_blast(EXTRA_DELAY_S + 0.08 * i, to + Vector3(cos(a), -0.4, sin(a)) * EXTRA_SPREAD_M, float(spec["blast"]) * 0.55, 0.5)
	if float(spec["burn"]) > 0.0:
		_burning = _puffs(ground + Vector3.UP * 0.2, 40 + 10 * level, 0.7, _fire_ramp())
		_burning.one_shot = false
		_burning.explosiveness = 0.0
		_burning.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_burning.emission_sphere_radius = float(spec["scorch"]) * 0.4
		_burning.direction = Vector3.UP
		_burning.spread = 15.0
		_burning.gravity = Vector3(0, 3.0, 0)
		_burning.initial_velocity_min = 0.3
		_burning.initial_velocity_max = 1.0
		_burning.scale_amount_min = 0.35
		_burning.scale_amount_max = 0.8
		_burning.scale_amount_curve = _shrink_curve()
	if spec["column"]:
		var tube := CylinderMesh.new()
		tube.top_radius = 0.9
		tube.bottom_radius = 1.4
		tube.height = 9.0
		tube.cap_top = false
		tube.cap_bottom = false
		_column = _mesh_node()
		_column.mesh = tube
		_column.position = ground + Vector3.UP * 4.5
		_column.material_override = _shell_material(color, false, 1.0, true)
		_column.visible = false
		_column_fire = _puffs(ground + Vector3.UP * 0.5, 50, 1.1, _fire_ramp())
		_column_fire.direction = Vector3.UP
		_column_fire.spread = 8.0
		_column_fire.initial_velocity_min = 7.0
		_column_fire.initial_velocity_max = 11.0
		_column_fire.damping_min = 3.0
		_column_fire.damping_max = 5.0
		_column_fire.scale_amount_min = 0.9
		_column_fire.scale_amount_max = 1.8
		_column_fire.scale_amount_curve = _grow_curve()


func _add_blast(delay: float, at: Vector3, radius: float, share: float) -> void:
	var ball := _ball(at, 1.0, _fire_material())
	ball.visible = false
	var fire := _puffs(at, int(float(spec["fire"]) * share), 0.75, _fire_ramp())
	fire.direction = Vector3.UP
	fire.spread = 180.0
	fire.initial_velocity_min = radius * 1.5
	fire.initial_velocity_max = radius * 3.0
	fire.damping_min = radius * 2.5
	fire.damping_max = radius * 4.0
	fire.gravity = Vector3(0, 2.0, 0)
	fire.scale_amount_min = radius * 0.6
	fire.scale_amount_max = radius * 1.1
	fire.scale_amount_curve = _grow_curve()
	var smoke := _puffs(at, int(float(spec["smoke"]) * share), 1.8, _smoke_ramp())
	smoke.direction = Vector3.UP
	smoke.spread = 60.0
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 2.5
	smoke.gravity = Vector3(0, 1.2, 0)
	smoke.scale_amount_min = radius * 0.7
	smoke.scale_amount_max = radius * 1.3
	smoke.scale_amount_curve = _grow_curve()
	var sparks := _spark_burst(at, int(float(spec["sparks"]) * share), 0.8 + 0.25 * radius, spec["core"])
	_blasts.append([delay, at, radius, ball, fire, smoke, sparks, false])


func _process(delta: float) -> void:
	if _orb == null:
		return
	_age += delta
	var since := _age - _flight
	if since < 0.0:
		_fly(_age / _flight)
		return
	if not _hit:
		_hit = true
		_orb.visible = false
		_halo.visible = false
		_trail.emitting = false
		_scorch.visible = true
		if _burning != null:
			_burning.emitting = true
		if _column != null:
			_column.visible = true
			_column_fire.emitting = true
	for blast: Array in _blasts:
		_draw_blast(blast, since - float(blast[0]))
	_light.position = _to
	_light.light_energy = (4.0 + 3.0 * float(spec["blast"])) * _fade(since, 0.0, 0.35)
	_light.omni_range = 4.0 + 3.0 * float(spec["blast"])
	for i in _waves.size():
		var ring: Array = spec["rings"][i]
		var spread := clampf((since - float(ring[1])) / 0.5, 0.0, 1.0)
		var wave := _waves[i]
		wave.visible = spread > 0.0 and spread < 1.0
		var mat := wave.material_override as ShaderMaterial
		mat.set_shader_parameter("radius", (1.0 - pow(1.0 - spread, 2.5)) / 1.1)
		mat.set_shader_parameter("fade", 1.0 - spread)
		mat.set_shader_parameter("width", 0.08)
	if _burning != null and since > float(spec["burn"]):
		_burning.emitting = false
	if _column != null:
		var rise := clampf(since / 0.3, 0.0, 1.0)
		_column.scale = Vector3(0.6 + 0.4 * rise, rise, 0.6 + 0.4 * rise)
		(_column.material_override as ShaderMaterial).set_shader_parameter("fade", rise * _fade(since, 0.3, 0.8))
	var life: float = spec["life"]
	(_scorch.material_override as StandardMaterial3D).albedo_color.a = 0.7 * _fade(since, life - _flight - 1.0, 0.9)
	_dim_sun(float(spec["dim"]) * _fade(since, 0.05, 0.5))
	_shake(float(spec["shake"]) * _fade(since, 0.0, 0.3))
	if _age > life:
		queue_free()


## The orb in flight: a shallow arc, turning as it goes.
func _fly(t: float) -> void:
	var at := _from.lerp(_to, t) + Vector3.UP * sin(t * PI) * 0.6
	_orb.position = at
	_orb.rotation.y = _age * 9.0
	_halo.position = at
	_trail.position = at
	_light.position = at
	(_orb.material_override as ShaderMaterial).set_shader_parameter("time", _age)


## One blast `t` seconds after it went off: the ball of fire swells, then burns away from inside.
func _draw_blast(blast: Array, t: float) -> void:
	var ball: MeshInstance3D = blast[3]
	if t < 0.0:
		return
	if not blast[7]:
		blast[7] = true
		(blast[4] as CPUParticles3D).emitting = true
		(blast[5] as CPUParticles3D).emitting = true
		(blast[6] as CPUParticles3D).emitting = true
	var radius: float = blast[2]
	var swell := clampf(t / SWELL_S, 0.0, 1.0)
	ball.visible = t < SWELL_S + FADE_S
	ball.scale = Vector3.ONE * radius * (0.3 + 0.7 * (1.0 - pow(1.0 - swell, 3.0)))
	var mat := ball.material_override as ShaderMaterial
	mat.set_shader_parameter("time", _age)
	mat.set_shader_parameter("burn", clampf((t - SWELL_S * 0.6) / FADE_S, 0.0, 1.0))


## Flame on a sphere: hottest where it faces the camera, licking noise moving up, and a "burn"
## that eats it away from the inside out (0 whole, 1 gone).
func _fire_material() -> ShaderMaterial:
	if _fire == null:
		_fire = Shader.new()
		_fire.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, fog_disabled;
uniform vec3 core : source_color;
uniform vec3 outer : source_color;
uniform float time = 0.0;
uniform float burn = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float facing = abs(dot(NORMAL, VIEW));
	float n = noise(UV * vec2(10.0, 5.0) + vec2(0.0, time * 3.0)) * 0.6 + noise(UV * vec2(22.0, 11.0) + vec2(time, time * 5.0)) * 0.4;
	float heat = facing * 0.75 + n * 0.45;
	vec3 c = mix(outer * 0.8, outer, smoothstep(0.2, 0.55, heat));
	c = mix(c, core, smoothstep(0.55, 0.9, heat));
	ALBEDO = c;
	// Thin and ragged at the edges, so it reads as flame rather than a solid ball.
	ALPHA = smoothstep(burn, burn + 0.2, n * 0.55 + facing * 0.55) * smoothstep(0.1, 0.6, facing + n * 0.3);
}
"""
	var m := ShaderMaterial.new()
	m.shader = _fire
	m.set_shader_parameter("core", spec["core"])
	m.set_shader_parameter("outer", color)
	return m


## Fire puffs: white-hot, then the level's colour, darkening as they fade.
func _fire_ramp() -> Gradient:
	var core: Color = spec["core"]
	return _ramp([[0.0, core], [0.2, color.lerp(core, 0.3)], [0.55, color * Color(0.8, 0.8, 0.8, 0.7)],
		[1.0, Color(color.r * 0.3, color.g * 0.3, color.b * 0.3, 0.0)]])


static func _smoke_ramp() -> Gradient:
	return _ramp([[0.0, Color(0.15, 0.13, 0.12, 0.0)], [0.15, Color(0.22, 0.2, 0.19, 0.55)],
		[1.0, Color(0.45, 0.44, 0.43, 0.0)]])


static func _grow_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, 0.35))
	c.add_point(Vector2(1, 1))
	return c


static func _shrink_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0.2))
	return c
