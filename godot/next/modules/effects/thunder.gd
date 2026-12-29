extends "res://modules/effects/vfx.gd"
## Thunder (Sorcerer): lightning from the sky into the target, then static rolling out across the
## ground like a ripple on water, with arcs crackling along its edge. Five levels, each plainly
## stronger (see LEVELS): Spark, one blue bolt; Surge, a brighter bolt with a fork striking beside
## it; Storm, violet, two forks and two rings; Tempest, three gold bolts converging, glowing cracks
## and a pillar of light; Wrath, five white-gold bolts from a spinning storm, a final dome of light
## and the widest shockwave.
##
## Add it to the world, then call strike(at, level). It frees itself when it has faded. A storm
## gathers overhead while a warning rune closes on the target, then each bolt is a fresh jagged
## path redrawn many times a second.

const SKY_M := 22.0
const BOLT_S := 0.18
const DIM_S := 0.45

## Per level: glow colour, bolt width, how many bolts and how far apart in time, ground forks,
## rings (each [radius m, delay s]), sparks, scorch size, sky dim, camera shake, the warning time
## and storm size, pillar, cracks, dome, lingering static, and how long the whole effect lasts.
const LEVELS := {
	1: {"name": "Spark", "glow": Color(0.35, 0.62, 1.0), "width": 1.0, "bolts": 1, "gap": 0.0, "forks": 0,
		"rings": [[4.0, 0.0]], "sparks": 36, "scorch": 2.2, "dim": 0.3, "shake": 0.0, "warn": 0.22,
		"vortex": 6.0, "pillar": false, "cracks": false, "dome": false, "linger": 0.0, "life": 1.5},
	2: {"name": "Surge", "glow": Color(0.3, 0.85, 1.0), "width": 1.25, "bolts": 1, "gap": 0.0, "forks": 1,
		"rings": [[5.5, 0.0]], "sparks": 60, "scorch": 2.8, "dim": 0.38, "shake": 0.06, "warn": 0.25,
		"vortex": 8.0, "pillar": false, "cracks": false, "dome": false, "linger": 0.25, "life": 1.7},
	3: {"name": "Storm", "glow": Color(0.66, 0.42, 1.0), "width": 1.5, "bolts": 1, "gap": 0.0, "forks": 2,
		"rings": [[7.0, 0.0], [4.5, 0.16]], "sparks": 90, "scorch": 3.4, "dim": 0.48, "shake": 0.12,
		"warn": 0.28, "vortex": 10.0, "pillar": false, "cracks": false, "dome": false, "linger": 0.45, "life": 1.9},
	4: {"name": "Tempest", "glow": Color(1.0, 0.82, 0.35), "width": 1.7, "bolts": 3, "gap": 0.11, "forks": 3,
		"rings": [[9.0, 0.0], [6.5, 0.12], [4.0, 0.3]], "sparks": 140, "scorch": 4.4, "dim": 0.62,
		"shake": 0.22, "warn": 0.32, "vortex": 13.0, "pillar": true, "cracks": true, "dome": false,
		"linger": 0.8, "life": 2.4},
	5: {"name": "Wrath", "glow": Color(1.0, 0.93, 0.7), "width": 1.9, "bolts": 5, "gap": 0.09, "forks": 4,
		"rings": [[12.0, 0.0], [9.0, 0.1], [6.0, 0.22], [12.0, 0.55]], "sparks": 220, "scorch": 5.5,
		"dim": 0.78, "shake": 0.35, "warn": 0.4, "vortex": 17.0, "pillar": true, "cracks": true,
		"dome": true, "linger": 1.2, "life": 3.0},
}

static var _cracks: Shader
static var _vortex: Shader
static var _rune: Shader

var _at := Vector3.ZERO
var _bolt_mesh: MeshInstance3D
var _arcs: MeshInstance3D
var _storm: MeshInstance3D
var _rune_mesh: MeshInstance3D
var _waves: Array[MeshInstance3D] = []
var _scorch: MeshInstance3D
var _shade: MeshInstance3D
var _crack_mesh: MeshInstance3D
var _pillar: MeshInstance3D
var _dome: MeshInstance3D
var _flash: OmniLight3D
var _sparks: CPUParticles3D
## Each bolt: [start time after landing, sky point, ground point, path].
var _strikes: Array = []
var _landed_once := false


## Starts the strike at `at` (the target's feet) at `level` 1-5; `tint` overrides the colour.
func strike(at: Vector3, level := 1, tint := Color(0, 0, 0, 0)) -> void:
	_begin(LEVELS, level, at, tint)
	_at = at
	_storm = _quad(Vector2.ONE * float(spec["vortex"]), _vortex_material())
	_storm.position = at + Vector3.UP * SKY_M
	_storm.rotation.x = -PI / 2
	_rune_mesh = _flat(at, 3.0 + 0.4 * level, _rune_material(), 0.035)
	_bolt_mesh = _mesh_node()
	_arcs = _mesh_node()
	for ring: Array in spec["rings"]:
		var wave := _flat(at, float(ring[0]) * 2.2, _ring_material(color), 0.03 + 0.005 * _waves.size())
		wave.visible = false
		_waves.append(wave)
	_scorch = _flat(at, spec["scorch"], _scorch_material(), 0.02)
	_scorch.visible = false
	_shade = _flat(at, 10.0 + 6.0 * level, _shade_material(), 0.025)
	if spec["cracks"]:
		_crack_mesh = _flat(at, 9.0, _cracks_material(), 0.028)
		_crack_mesh.visible = false
	if spec["pillar"]:
		_pillar = _pillar_node()
	if spec["dome"]:
		_dome = _ball(at, 1.0, _shell_material(color, true, 1.5))
		_dome.visible = false
	_flash = OmniLight3D.new()
	_flash.light_color = color.lerp(Color.WHITE, 0.4)
	_flash.omni_range = 12.0 + 6.0 * level
	_flash.light_energy = 0.0
	_flash.position = at + Vector3.UP * 1.5
	add_child(_flash)
	_sparks = _spark_burst(at + Vector3.UP * 0.3, spec["sparks"], 1.0 + 0.35 * (level - 1), color.lerp(CORE, 0.6))
	# The main bolts: the first straight down, later ones from further round the sky, converging.
	for i in int(spec["bolts"]):
		var a := _rng.randf() * TAU
		var sky := at + Vector3.UP * SKY_M + (Vector3(cos(a), 0, sin(a)) * 6.0 if i > 0 else Vector3.ZERO)
		_strikes.append([i * float(spec["gap"]), sky, at, PackedVector3Array()])


func _process(delta: float) -> void:
	if _bolt_mesh == null:
		return
	_age += delta
	var landed := _age - float(spec["warn"])
	_sky(landed)
	if landed < 0.0:
		if _rng.randf() < 0.3:
			var mesh := ImmediateMesh.new()
			_add_arcs(mesh, _storm.position, 3.0, 2 + int(spec["forks"]), 0.8)
			_arcs.mesh = mesh
		else:
			_arcs.mesh = null
		return
	if not _landed_once:
		_landed_once = true
		_scorch.visible = true
		_sparks.emitting = true
		if _crack_mesh != null:
			_crack_mesh.visible = true
	_draw_bolts(landed, delta)
	_draw_waves(landed)
	var latest := 0.0
	for s: Array in _strikes:
		if float(s[0]) <= landed:
			latest = maxf(latest, float(s[0]))
	# The flash peaks again with each bolt as it lands.
	_flash.light_energy = (7.0 + 5.0 * float(spec["width"])) * _fade(landed, latest, 0.25)
	(_rune_mesh.material_override as ShaderMaterial).set_shader_parameter("fade", _fade(landed, 0.0, 0.15))
	var since_last := landed - _last_bolt_start()
	if _crack_mesh != null:
		var cracks := _crack_mesh.material_override as ShaderMaterial
		cracks.set_shader_parameter("glow", _fade(landed, 0.2, 1.6))
		cracks.set_shader_parameter("time", _age)
	if _pillar != null:
		var rise := clampf(since_last / 0.4, 0.0, 1.0)
		_pillar.scale = Vector3(1.0 + 1.5 * rise, 0.3 + 0.7 * rise, 1.0 + 1.5 * rise)
		(_pillar.material_override as ShaderMaterial).set_shader_parameter("fade", clampf(rise * 3.0, 0.0, 1.0) * _fade(landed, 0.3, 0.6))
	if _dome != null:
		# A shell of light swelling out over the impact after the last bolt, then gone.
		var swell := clampf(since_last / 0.5, 0.0, 1.0)
		_dome.visible = swell > 0.0 and swell < 1.0
		var r := 1.0 + 6.0 * (1.0 - pow(1.0 - swell, 3.0))
		_dome.scale = Vector3(r, r * 0.6, r)
		(_dome.material_override as ShaderMaterial).set_shader_parameter("fade", 1.0 - swell)
	var life: float = spec["life"]
	(_scorch.material_override as StandardMaterial3D).albedo_color.a = 0.65 * _fade(landed, life - 1.2, 0.9)
	_shake(float(spec["shake"]) * _fade(since_last, 0.0, 0.35) if since_last >= 0.0 else 0.0)
	if _age > life:
		queue_free()


## The warning and the strike's moment: the storm gathers, the sun dims, then both return.
func _sky(landed: float) -> void:
	var gather := clampf(_age / float(spec["warn"]), 0.0, 1.0)
	var dim := gather * _fade(landed, 0.1 + _last_bolt_start(), DIM_S)
	var storm := _storm.material_override as ShaderMaterial
	storm.set_shader_parameter("strength", dim)
	storm.set_shader_parameter("time", _age)
	storm.set_shader_parameter("flash", clampf(1.0 - absf(landed) / 0.12, 0.0, 1.0))
	var rune := _rune_mesh.material_override as ShaderMaterial
	rune.set_shader_parameter("close", gather)
	rune.set_shader_parameter("time", _age)
	(_shade.material_override as ShaderMaterial).set_shader_parameter("strength", dim * (0.6 + 0.2 * float(spec["dim"])))
	_dim_sun(float(spec["dim"]) * dim)


func _last_bolt_start() -> float:
	return (int(spec["bolts"]) - 1) * float(spec["gap"])


func _draw_bolts(landed: float, delta: float) -> void:
	var mesh := ImmediateMesh.new()
	var any := false
	var width: float = spec["width"]
	for s: Array in _strikes:
		var t: float = landed - float(s[0])
		if t < 0.0 or t > BOLT_S:
			continue
		var path: PackedVector3Array = s[3]
		if path.is_empty() or int(t * 40.0) != int((t - delta) * 40.0):
			path = _jagged(s[1], s[2], 7, 2.2)
			s[3] = path
		var left := 1.0 - t / BOLT_S
		_bolt(mesh, path, width, left)
		# Forks off the bolt; from Surge on, some reach the ground beside the target.
		for fork in 1 + int(spec["forks"]):
			var start := path[_rng.randi_range(path.size() / 5, path.size() * 3 / 5)]
			var end: Vector3
			if fork > 0:
				var a := _rng.randf() * TAU
				end = _at + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(2.0, 4.5)
			else:
				end = start + Vector3(_rng.randf_range(-1, 1), -1.2, _rng.randf_range(-1, 1)).normalized() * 4.0
			_ribbon(mesh, _jagged(start, end, 4, 0.9), 0.18 * width, color.lerp(CORE, 0.5) * Color(1, 1, 1, 0.85 * left), true)
		any = true
	_bolt_mesh.mesh = mesh if any else null


func _draw_waves(landed: float) -> void:
	var crackle := ImmediateMesh.new()
	var arcs := 0
	for i in _waves.size():
		var ring: Array = spec["rings"][i]
		var reach: float = ring[0]
		var spread := clampf((landed - 0.03 - float(ring[1])) / (0.55 + 0.05 * reach), 0.0, 1.0)
		var wave := _waves[i]
		wave.visible = spread > 0.0 and spread < 1.0
		if not wave.visible:
			continue
		var radius := reach * (1.0 - pow(1.0 - spread, 2.2))
		var mat := wave.material_override as ShaderMaterial
		mat.set_shader_parameter("radius", radius / (reach * 1.1))
		mat.set_shader_parameter("fade", 1.0 - spread)
		mat.set_shader_parameter("time", _age + i)
		mat.set_shader_parameter("width", 0.05 + 0.015 * float(spec["width"]))
		arcs += _add_arcs(crackle, _at, radius, 4 + 3 * int(spec["width"]), 1.0 - spread)
	# Static that lingers over the scorch after the waves have gone.
	var linger: float = spec["linger"]
	if linger > 0.0 and landed < 0.6 + linger and _rng.randf() < 0.5:
		var fade := clampf(1.0 - (landed - 0.6) / linger, 0.2, 1.0)
		arcs += _add_arcs(crackle, _at, _rng.randf_range(0.5, float(spec["scorch"]) * 0.6), 2, fade)
	_arcs.mesh = crackle if arcs > 0 else null


## A soft column of light rising from the impact (Tempest and Wrath).
func _pillar_node() -> MeshInstance3D:
	var tube := CylinderMesh.new()
	tube.top_radius = 0.5
	tube.bottom_radius = 0.9
	tube.height = 12.0
	tube.radial_segments = 16
	tube.cap_top = false
	tube.cap_bottom = false
	var node := _mesh_node()
	node.mesh = tube
	node.position = _at + Vector3.UP * 6.0
	node.material_override = _shell_material(color, false, 0.9, true)
	return node


## The storm overhead: a dark spiral of cloud turning round the strike point, lit from inside
## when a bolt leaves it.
func _vortex_material() -> ShaderMaterial:
	if _vortex == null:
		_vortex = Shader.new()
		_vortex.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
uniform float strength = 0.0;
uniform float time = 0.0;
uniform float flash = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	// Spiral arms: the angle twists with distance and turns over time.
	float spin = a + r * 4.0 - time * 2.5;
	vec2 q = vec2(cos(spin), sin(spin)) * r * 3.0;
	float cloud = noise(q + time * 0.3) * 0.6 + noise(q * 2.3 - time * 0.5) * 0.4;
	float arms = 0.5 + 0.5 * sin(spin * 3.0);
	float body = smoothstep(0.25, 0.75, cloud * (0.6 + 0.6 * arms)) * (1.0 - smoothstep(0.55, 1.0, r));
	vec3 dark = vec3(0.07, 0.08, 0.14);
	vec3 lit = mix(tint, vec3(1.0), 0.5);
	ALBEDO = mix(dark, lit, flash * (1.0 - r) + 0.25 * (1.0 - smoothstep(0.0, 0.3, r)) * strength);
	ALPHA = clamp(body * strength * 0.9 + flash * (1.0 - smoothstep(0.0, 0.5, r)) * 0.8, 0.0, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = _vortex
	m.set_shader_parameter("tint", color)
	return m


## The warning on the ground: a ring of runes that closes in on the target before the bolt lands,
## so the target can see it coming.
func _rune_material() -> ShaderMaterial:
	if _rune == null:
		_rune = Shader.new()
		_rune.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
uniform float close = 0.0;
uniform float fade = 1.0;
uniform float time = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float radius = mix(0.95, 0.25, close);
	float ring = 1.0 - smoothstep(0.0, 0.035, abs(r - radius));
	// Rune marks: short ticks round the ring, turning as it closes.
	float ticks = step(0.7, fract((a + time * 3.0) * 12.0 / 6.28318)) * (1.0 - smoothstep(0.0, 0.08, abs(r - radius + 0.07)));
	float centre = (1.0 - smoothstep(0.0, 0.12, r)) * close;
	ALBEDO = mix(tint, vec3(1.0), 0.4 + 0.6 * centre);
	ALPHA = clamp((ring + ticks * 0.8 + centre * 0.7) * fade * (0.4 + 0.6 * close), 0.0, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = _rune
	m.set_shader_parameter("tint", color)
	return m


## Glowing cracks spreading out from the impact (Tempest and Wrath), fading as they cool.
func _cracks_material() -> ShaderMaterial:
	if _cracks == null:
		_cracks = Shader.new()
		_cracks.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
uniform float glow = 1.0;
uniform float time = 0.0;
float hash(float n) { return fract(sin(n) * 43758.5453); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) / 6.28318 + 0.5;
	// Nine jagged rays, each wandering a little as it runs outward.
	float rays = 9.0;
	float id = floor(a * rays);
	float wander = 0.05 * sin(r * 22.0 + id * 3.1) + 0.03 * sin(r * 51.0 + id * 7.3);
	float centre = (id + 0.5 + (hash(id) - 0.5) * 0.4) / rays + wander / rays;
	float line = 1.0 - smoothstep(0.0, 0.012 + 0.01 * (1.0 - r), abs(a - centre));
	float reach = 0.45 + 0.5 * hash(id + 5.0);
	float along = (1.0 - smoothstep(reach * 0.7, reach, r)) * smoothstep(0.05, 0.12, r);
	float flicker = 0.75 + 0.25 * sin(time * 40.0 + id);
	ALBEDO = mix(tint, vec3(1.0), 0.5) * line * along * glow * flicker * 2.0;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _cracks
	m.set_shader_parameter("tint", color)
	return m
