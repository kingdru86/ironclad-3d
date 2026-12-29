extends Node3D
## The parts every skill effect is built from: a level table, ribbons of light (lightning and
## arcs), glows that still read on a bright day, rings, shells, puffs of fire or smoke, sparks,
## scorch marks, a brief dim of the sun and a camera shake. Each effect extends this, picks its
## row from its own LEVELS with _begin() and builds from these parts; a new skill is a new script.
##
## Several effects can dim the same sun or shake the same camera at once: each records its share
## on that node and the strongest wins, so when the last one ends the node is back as it was.

const CORE := Color(1, 1, 1)
## The sun dims and the camera shakes only for effects this close to the camera.
const NEAR_CAMERA_M := 40.0

static var _additive_shader: Shader
static var _solid_shader: Shader
static var _ring_shader: Shader
static var _shell_shader: Shader
static var _shade_shader: Shader
static var _puff_shader: Shader

## The row of the effect's LEVELS table in use, and its colour.
var spec: Dictionary = {}
var color := Color.WHITE
var _age := 0.0
var _rng := RandomNumberGenerator.new()
var _sun: DirectionalLight3D
var _camera: Camera3D
var _near := false


## Picks the level's settings (levels outside the table are clamped to it), the colour (`tint`
## overrides it when its alpha is above zero) and whether the effect is near the camera.
func _begin(levels: Dictionary, level: int, at: Vector3, tint: Color) -> void:
	spec = levels[clampi(level, 1, levels.size())]
	color = tint if tint.a > 0.0 else spec["glow"]
	_rng.randomize()
	_camera = get_viewport().get_camera_3d()
	_near = _camera != null and _camera.global_position.distance_to(at) < NEAR_CAMERA_M
	if _near:
		for light in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
			if light.visible:
				_sun = light
				break


func _exit_tree() -> void:
	_dim_sun(0.0)
	_shake(0.0)


## Dims the sun by `amount` (0 to 1) while this effect wants it.
func _dim_sun(amount: float) -> void:
	if _sun == null or not is_instance_valid(_sun):
		return
	if not _sun.has_meta("vfx_sun_base"):
		_sun.set_meta("vfx_sun_base", _sun.light_energy)
	var base: float = _sun.get_meta("vfx_sun_base")
	var strongest := _share(_sun, "vfx_sun_dims", amount)
	_sun.light_energy = base * (1.0 - strongest)
	if strongest <= 0.0:
		_sun.remove_meta("vfx_sun_base")
		_sun.remove_meta("vfx_sun_dims")


## Shakes the camera by up to `amount` metres, through its offsets so a follow camera still works.
func _shake(amount: float) -> void:
	if not _near or _camera == null or not is_instance_valid(_camera):
		return
	var strongest := _share(_camera, "vfx_shakes", amount)
	_camera.h_offset = _rng.randf_range(-1.0, 1.0) * strongest
	_camera.v_offset = _rng.randf_range(-1.0, 1.0) * strongest


## Records this effect's `amount` under `key` on `node` and returns the largest share there.
func _share(node: Object, key: String, amount: float) -> float:
	var shares: Dictionary = node.get_meta(key, {})
	if amount > 0.0:
		shares[get_instance_id()] = amount
	else:
		shares.erase(get_instance_id())
	node.set_meta(key, shares)
	var strongest := 0.0
	for share: float in shares.values():
		strongest = maxf(strongest, share)
	return strongest


## 1 at `start`, falling to 0 over `length` seconds of `t`; 1 before it starts.
static func _fade(t: float, start: float, length: float) -> float:
	return clampf(1.0 - (t - start) / length, 0.0, 1.0)


## A path from `from` to `to`, split `depth` times with each midpoint pushed sideways.
func _jagged(from: Vector3, to: Vector3, depth: int, sway: float) -> PackedVector3Array:
	var points := PackedVector3Array([from, to])
	var push := sway
	for step in depth:
		var next := PackedVector3Array()
		for i in points.size() - 1:
			var mid := (points[i] + points[i + 1]) * 0.5
			mid += Vector3(_rng.randf_range(-push, push), _rng.randf_range(-push, push) * 0.3, _rng.randf_range(-push, push))
			next.append(points[i])
			next.append(mid)
		next.append(points[-1])
		points = next
		push *= 0.55
	points[-1] = to
	return points


## A bolt of lightning along `path`: a wide soft glow (`halo`, for bolts seen from afar), a
## lighter inner glow and a white core.
func _bolt(mesh: ImmediateMesh, path: PackedVector3Array, width: float, strength: float, halo := true) -> void:
	if halo:
		_ribbon(mesh, path, 1.3 * width * strength, color * Color(1, 1, 1, 0.3 * strength), true)
	_ribbon(mesh, path, 0.7 * width, color.lerp(CORE, 0.35) * Color(1, 1, 1, 0.9 * strength), true)
	_ribbon(mesh, path, 0.28 * width, CORE * Color(1, 1, 1, strength))


## Short arcs of lightning jumping along a circle of `radius` round `centre`. Returns how many.
func _add_arcs(mesh: ImmediateMesh, centre: Vector3, radius: float, count: int, strength: float) -> int:
	for i in count:
		var a := _rng.randf() * TAU
		var b := a + _rng.randf_range(0.25, 0.6)
		var lift := Vector3.UP * 0.12
		var arc := _jagged(centre + Vector3(cos(a), 0, sin(a)) * radius + lift, centre + Vector3(cos(b), 0, sin(b)) * radius + lift, 3, 0.35)
		_ribbon(mesh, arc, 0.3, color * Color(1, 1, 1, 0.85 * strength), true)
		_ribbon(mesh, arc, 0.09, CORE * Color(1, 1, 1, strength))
	return count


## A strip `width` wide along `path`, turned to face the camera; `solid` for the glow layers.
func _ribbon(mesh: ImmediateMesh, path: PackedVector3Array, width: float, tint: Color, solid := false) -> void:
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else path[0] + Vector3(0, 5, 10)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _solid_material() if solid else _additive_material())
	for i in path.size():
		var along := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := along.cross((eye - path[i]).normalized()).normalized() * width * 0.5
		mesh.surface_set_color(tint)
		mesh.surface_add_vertex(path[i] - side)
		mesh.surface_set_color(tint)
		mesh.surface_add_vertex(path[i] + side)
	mesh.surface_end()


## A one-shot burst of glowing sparks at `at`, ready for `emitting = true`.
func _spark_burst(at: Vector3, count: int, power: float, tint: Color) -> CPUParticles3D:
	var sparks := _particles(count, 0.7 * power)
	sparks.position = at
	sparks.direction = Vector3.UP
	sparks.spread = 75.0
	sparks.initial_velocity_min = 4.0 * power
	sparks.initial_velocity_max = 9.0 * power
	sparks.gravity = Vector3(0, -14, 0)
	sparks.scale_amount_min = 0.05
	sparks.scale_amount_max = 0.12
	var dot := SphereMesh.new()
	dot.radius = 0.5
	dot.height = 1.0
	dot.radial_segments = 6
	dot.rings = 3
	dot.material = _material(tint, true)
	sparks.mesh = dot
	return sparks


## One-shot particles drawn as soft round puffs that always face the camera, such as fire, mist
## or smoke. `ramp` colours each puff over its life.
func _puffs(at: Vector3, count: int, life: float, ramp: Gradient) -> CPUParticles3D:
	var puffs := _particles(count, life)
	puffs.position = at
	puffs.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.material = _puff_material()
	puffs.mesh = quad
	return puffs


func _particles(count: int, life: float) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.emitting = false
	particles.amount = maxi(1, count)
	particles.lifetime = life
	particles.explosiveness = 1.0
	add_child(particles)
	return particles


## A gradient of colours over a puff's life: [[time 0-1, colour], ...].
static func _ramp(stops: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(stops.map(func(s: Array) -> float: return s[0]))
	g.colors = PackedColorArray(stops.map(func(s: Array) -> Color: return s[1]))
	return g


## Puffs: turned to face the camera, soft round edges, coloured and faded by the particle's
## colour. (A standard material with vertex colours ignores their alpha on this renderer, so
## particles not yet born would show as black.)
static func _puff_material() -> ShaderMaterial:
	if _puff_shader == null:
		_puff_shader = Shader.new()
		_puff_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
void vertex() {
	mat4 facing = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * (1.0 - smoothstep(0.15, 1.0, r));
}
"""
	var m := ShaderMaterial.new()
	m.shader = _puff_shader
	return m


static func _soft_dot() -> GradientTexture2D:
	var dot := GradientTexture2D.new()
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.gradient = Gradient.new()
	dot.gradient.set_color(0, Color.WHITE)
	dot.gradient.set_color(1, Color(1, 1, 1, 0))
	return dot


func _mesh_node() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _quad(size: Vector2, material: Material) -> MeshInstance3D:
	var plane := QuadMesh.new()
	plane.size = size
	var node := _mesh_node()
	node.mesh = plane
	node.material_override = material
	return node


## A square `size` metres across lying flat on the ground at `at`, raised by `lift`.
func _flat(at: Vector3, size: float, material: Material, lift: float) -> MeshInstance3D:
	var node := _quad(Vector2.ONE * size, material)
	node.position = at + Vector3.UP * lift
	node.rotation.x = -PI / 2
	return node


## A sphere of `radius` at `at` drawn with `material`.
func _ball(at: Vector3, radius: float, material: Material, segments := 24) -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = segments
	ball.rings = segments / 2
	var node := _mesh_node()
	node.mesh = ball
	node.position = at
	node.material_override = material
	return node


static func _material(tint: Color, glowing := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	if glowing:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


## A dark soft mark on the ground, faded by its alpha.
static func _scorch_material() -> StandardMaterial3D:
	var m := _material(Color(0.05, 0.05, 0.08, 0.65))
	m.albedo_texture = _soft_dot()
	return m


## Solid colour from the vertex colour: a glow that still shows on a bright background.
static func _solid_material() -> Material:
	if _solid_shader == null:
		_solid_shader = Shader.new()
		_solid_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _solid_shader
	return m


static func _additive_material() -> Material:
	if _additive_shader == null:
		_additive_shader = Shader.new()
		_additive_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
void fragment() {
	ALBEDO = COLOR.rgb * COLOR.a;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _additive_shader
	return m


## Darkens the ground under an effect, softly to nothing at the edge; set "strength".
static func _shade_material() -> ShaderMaterial:
	if _shade_shader == null:
		_shade_shader = Shader.new()
		_shade_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
uniform float strength = 0.0;
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.02, 0.03, 0.08);
	ALPHA = strength * (1.0 - smoothstep(0.15, 1.0, r));
}
"""
	var m := ShaderMaterial.new()
	m.shader = _shade_shader
	return m


## A ring spreading across the ground; set "radius" (0-1 of the quad), "fade", "time", "width".
## `crackle` makes bright filaments along it (electric); 0 gives a smooth band (fire, frost).
func _ring_material(tint: Color, crackle := 1.0) -> ShaderMaterial:
	if _ring_shader == null:
		_ring_shader = Shader.new()
		_ring_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color = vec3(0.35, 0.62, 1.0);
uniform float radius = 0.0;
uniform float fade = 1.0;
uniform float time = 0.0;
uniform float width = 0.06;
uniform float crackle_amount = 1.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	// The wavefront wobbles a little; with crackle it breaks into bright filaments.
	float wobble = 0.02 * sin(a * 9.0 + time * 30.0) + 0.015 * sin(a * 23.0 - time * 47.0);
	float edge = abs(r - radius - wobble);
	float band = 1.0 - smoothstep(0.0, width, edge);
	float trail = (1.0 - smoothstep(0.0, 0.25, radius - r)) * step(r, radius) * 0.35;
	float crackle = mix(0.5, step(0.55, hash(floor(vec2(a * 40.0, time * 30.0)))), crackle_amount);
	float grain = mix(0.75, 0.5 + 0.5 * hash(floor(vec2(a * 80.0, r * 60.0 + time * 20.0))), crackle_amount);
	float glow = band * (0.6 + 0.8 * crackle) + trail * grain;
	ALBEDO = mix(tint, vec3(1.0), band * crackle * 0.7);
	ALPHA = clamp(glow * fade * 1.4, 0.0, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = _ring_shader
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("crackle_amount", crackle)
	return m


## A shell of light for beams, domes and bubbles; set "fade". `edge` lights the rim (a bubble or
## dome), otherwise the middle (a beam); `top_fade` fades it out towards the top of its UVs.
func _shell_material(tint: Color, edge: bool, gain := 1.0, top_fade := false) -> ShaderMaterial:
	if _shell_shader == null:
		_shell_shader = Shader.new()
		_shell_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
uniform float fade = 0.0;
uniform float edge = 1.0;
uniform float gain = 1.0;
uniform float top_fade = 0.0;
void fragment() {
	float facing = abs(dot(NORMAL, VIEW));
	float light = mix(pow(facing, 2.5), pow(1.0 - facing, 3.0), edge);
	float up = mix(1.0, (1.0 - UV.y) * (1.0 - UV.y), top_fade);
	ALBEDO = mix(tint, vec3(1.0), 0.45) * light * up * fade * gain;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _shell_shader
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("edge", 1.0 if edge else 0.0)
	m.set_shader_parameter("gain", gain)
	m.set_shader_parameter("top_fade", 1.0 if top_fade else 0.0)
	return m
