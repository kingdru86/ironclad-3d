extends "res://modules/effects/vfx.gd"
## Mana Shield (Sorcerer): a bubble of arcane energy round the caster that ripples where it is
## struck and shatters when it breaks. Five levels, each plainly stronger (see LEVELS): Ward, a
## faint blue bubble; Aegis, azure with a lattice of hexagons; Bastion, violet, with rings of runes
## turning round it; Sanctum, magenta, a second shell and motes of light circling; Eternal Ward,
## gold-white crystal with a halo crowning the caster.
##
## Add it to the world, then call cast(holder, level, seconds); it follows `holder`. Call hit(from)
## when the shield absorbs a blow from the point `from`, and shatter() when it breaks; it shatters
## by itself when its time runs out and frees itself after.

## Per level: colour, bubble radius, hexagon lattice, rune rings, second shell, motes, halo.
const LEVELS := {
	1: {"name": "Ward", "glow": Color(0.35, 0.6, 1.0), "radius": 1.05, "hex": 0.0, "runes": 0, "inner": false,
		"motes": 0, "halo": false},
	2: {"name": "Aegis", "glow": Color(0.3, 0.8, 1.0), "radius": 1.1, "hex": 0.6, "runes": 0, "inner": false,
		"motes": 0, "halo": false},
	3: {"name": "Bastion", "glow": Color(0.62, 0.42, 1.0), "radius": 1.15, "hex": 0.8, "runes": 2, "inner": false,
		"motes": 0, "halo": false},
	4: {"name": "Sanctum", "glow": Color(0.95, 0.38, 0.9), "radius": 1.2, "hex": 0.9, "runes": 2, "inner": true,
		"motes": 6, "halo": false},
	5: {"name": "Eternal Ward", "glow": Color(1.0, 0.85, 0.45), "radius": 1.3, "hex": 1.2, "runes": 3, "inner": true,
		"motes": 10, "halo": true},
}
## The bubble sits round the chest, this far above the holder's feet.
const CENTRE_M := 1.0
const RAISE_S := 0.25
const RIPPLE_S := 0.55
const SHATTER_S := 0.4

static var _bubble: Shader
static var _glyphs: Shader

var _holder: Node3D
var _duration := 0.0
var _shell: MeshInstance3D
var _inner: MeshInstance3D
var _rings: Array[MeshInstance3D] = []
var _motes: Array[MeshInstance3D] = []
var _halo: MeshInstance3D
var _shards: CPUParticles3D
var _light: OmniLight3D
var _last_hit := -10.0
## When it shattered (seconds since the cast), or -1 while it holds.
var _broke_at := -1.0


## Raises the shield round `holder` at `level` 1-5 for `seconds`; `tint` overrides the colour.
func cast(holder: Node3D, level := 1, seconds := 5.0, tint := Color(0, 0, 0, 0)) -> void:
	_holder = holder
	_duration = seconds
	_begin(LEVELS, level, holder.global_position, tint)
	var radius: float = spec["radius"]
	_shell = _ball(Vector3.ZERO, radius, _bubble_material(1.0), 32)
	if spec["inner"]:
		_inner = _ball(Vector3.ZERO, radius * 0.82, _bubble_material(0.6), 24)
	for i in int(spec["runes"]):
		var ring := _quad(Vector2.ONE * radius * (2.5 + 0.25 * i), _glyph_material())
		_rings.append(ring)
	for i in int(spec["motes"]):
		_motes.append(_ball(Vector3.ZERO, 0.06, _material(color.lerp(CORE, 0.5), true), 8))
	if spec["halo"]:
		var torus := TorusMesh.new()
		torus.inner_radius = 0.32
		torus.outer_radius = 0.4
		_halo = _mesh_node()
		_halo.mesh = torus
		_halo.material_override = _material(color.lerp(CORE, 0.4), true)
	_shards = _spark_burst(Vector3.ZERO, 40 + 15 * level, 0.7, color.lerp(CORE, 0.5))
	_shards.spread = 180.0
	_light = OmniLight3D.new()
	_light.light_color = color
	_light.omni_range = 4.0
	add_child(_light)
	_follow()


## The shield takes a blow from the point `from`: a ripple spreads from where it struck.
func hit(from: Vector3) -> void:
	if _shell == null or _broke_at >= 0.0:
		return
	var centre := _holder.global_position + Vector3.UP * CENTRE_M
	var towards := (from - centre).normalized()
	for shell in [_shell, _inner]:
		if shell != null:
			(shell.material_override as ShaderMaterial).set_shader_parameter("hit_dir", towards)
	_last_hit = _age


## Breaks the shield now: it flares, bursts outward and is gone.
func shatter() -> void:
	if _shell == null or _broke_at >= 0.0:
		return
	_broke_at = _age
	_shards.position = _shell.position
	_shards.emitting = true


func _process(delta: float) -> void:
	if _shell == null:
		return
	_age += delta
	if not is_instance_valid(_holder):
		queue_free()
		return
	if _broke_at < 0.0 and _age > _duration:
		shatter()
	_follow()
	var raise := clampf(_age / RAISE_S, 0.0, 1.0)
	var grow := 1.0 - pow(1.0 - raise, 3.0)
	var broken := clampf((_age - _broke_at) / SHATTER_S, 0.0, 1.0) if _broke_at >= 0.0 else 0.0
	var fade := (0.4 + 0.6 * grow) * (1.0 - broken)
	var ripple := clampf((_age - _last_hit) / RIPPLE_S, 0.0, 1.0)
	var flare := _fade(_age, 0.0, 0.3) + broken * (1.0 - broken) * 3.0
	for shell in [_shell, _inner]:
		if shell == null:
			continue
		shell.scale = Vector3.ONE * (grow + 0.35 * broken)
		var mat := shell.material_override as ShaderMaterial
		mat.set_shader_parameter("fade", fade)
		mat.set_shader_parameter("time", _age)
		mat.set_shader_parameter("ripple", ripple)
		mat.set_shader_parameter("flare", flare)
	for i in _rings.size():
		var ring := _rings[i]
		ring.basis = Basis.from_euler(Vector3(PI / 2 + 0.5 * sin(_age * 0.7 + i * 2.1), _age * (1.2 - 0.5 * i), 0.4 * i)).scaled(Vector3.ONE * grow)
		(ring.material_override as ShaderMaterial).set_shader_parameter("fade", fade)
		(ring.material_override as ShaderMaterial).set_shader_parameter("time", _age * (1.0 + i))
	for i in _motes.size():
		var a := _age * 2.0 + TAU * i / _motes.size()
		var tilt := 0.6 * sin(_age * 1.3 + i)
		var r: float = float(spec["radius"]) * 1.15
		_motes[i].position = _shell.position + Vector3(cos(a) * r, tilt * r, sin(a) * r) * grow
		_motes[i].visible = broken < 1.0
	if _halo != null:
		_halo.position = _holder.global_position + Vector3.UP * (2.05 + 0.04 * sin(_age * 3.0))
		_halo.rotation.y = _age * 1.5
		_halo.scale = Vector3.ONE * grow * (1.0 - broken)
	_light.position = _shell.position
	_light.light_energy = (0.6 + 1.5 * flare + (1.0 - ripple)) * (1.0 - broken)
	if _broke_at >= 0.0 and _age > _broke_at + 1.0:
		queue_free()


## Keeps everything centred on the holder's chest.
func _follow() -> void:
	var centre := _holder.global_position + Vector3.UP * CENTRE_M
	for shell in [_shell, _inner]:
		if shell != null:
			shell.position = centre
	for ring in _rings:
		ring.position = centre


## The bubble: clear in the middle, bright at its rim, a lattice of hexagons, a shimmer drifting up
## and a ripple spreading from "hit_dir" ("ripple" 0 when struck, 1 when settled).
func _bubble_material(gain: float) -> ShaderMaterial:
	if _bubble == null:
		_bubble = Shader.new()
		_bubble.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
uniform float fade = 0.0;
uniform float hex = 0.0;
uniform float time = 0.0;
uniform vec3 hit_dir = vec3(0.0, 0.0, 1.0);
uniform float ripple = 1.0;
uniform float flare = 0.0;
uniform float gain = 1.0;
varying vec3 dir;
void vertex() {
	dir = normalize(VERTEX);
}
float hex_edge(vec2 p) {
	vec2 r = vec2(1.0, 1.732);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 q = abs(g);
	return smoothstep(0.4, 0.48, max(dot(q, vec2(0.5, 0.866)), q.x));
}
void fragment() {
	float facing = abs(dot(NORMAL, VIEW));
	float rim = pow(1.0 - facing, 2.5);
	vec2 sphere = vec2(atan(dir.z, dir.x) * 2.5, asin(dir.y) * 3.0);
	float lattice = hex_edge(sphere * 2.0) * hex;
	float shimmer = 0.5 + 0.5 * sin(dir.y * 14.0 - time * 4.0 + sin(dir.x * 6.0 + time));
	float angle = acos(clamp(dot(dir, hit_dir), -1.0, 1.0));
	float wave = exp(-pow((angle - ripple * 2.6) * 5.0, 2.0)) * (1.0 - ripple);
	float spot = exp(-angle * 10.0) * (1.0 - ripple);
	float light = 0.05 + rim * 0.9 + lattice * (0.18 + rim * 0.6) + shimmer * rim * 0.25 + wave * 0.8 + spot * 0.7;
	ALBEDO = mix(tint, vec3(1.0), clamp(wave + spot + flare * 0.3, 0.0, 1.0) * 0.6) * light * fade * gain * (1.0 + flare);
}
"""
	var m := ShaderMaterial.new()
	m.shader = _bubble
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("hex", spec["hex"])
	m.set_shader_parameter("gain", gain)
	return m


## A ring of turning runes: a thin band with glyph marks along it.
func _glyph_material() -> ShaderMaterial:
	if _glyphs == null:
		_glyphs = Shader.new()
		_glyphs.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
uniform float fade = 0.0;
uniform float time = 0.0;
float hash(float n) { return fract(sin(n) * 43758.5453); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) / 6.28318 + 0.5;
	float band = 1.0 - smoothstep(0.0, 0.012, abs(r - 0.9));
	// Glyphs: 24 cells round the ring, each a few random strokes inside a narrow band.
	float cell = floor(a * 24.0);
	float u = fract(a * 24.0);
	float v = (r - 0.78) / 0.09;
	float strokes = step(0.5, hash(cell * 7.0 + floor(u * 3.0) + floor(v * 3.0) * 3.0));
	float glyph = strokes * step(0.15, u) * step(u, 0.85) * step(0.0, v) * step(v, 1.0);
	ALBEDO = mix(tint, vec3(1.0), 0.3) * (band * 1.2 + glyph * 0.8) * fade;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _glyphs
	m.set_shader_parameter("tint", color)
	return m
