extends "res://modules/effects/vfx.gd"
## Plays a skill from a recipe: a list of parts (a slash, a ring on the ground, a zone, puffs,
## sparks, a shell, a beam, arrows or orbs in flight, a cone of light, a dash trail, a glyph over
## a head, glowing cracks, circling motes, a flash) each with its own timing and settings. Any
## setting may be one value or five, one per level, and a part with "from" appears only from that
## level on, so every level is plainly stronger. Recipes live in the class files in skills/.
##
## Add it to the world, then call play(recipe, level, caster, target, targets). `caster` is the
## caster's node (its feet); `target` the main target's feet; `targets` every target's feet, for
## parts placed "each". It frees itself when every part has finished.
##
## A part says where it goes with "at": "caster" (follows the caster when "follow" is true),
## "target", "each" (one per target), "front" (ahead of the caster by "ahead" metres) or "hit"
## (where a projectile landed; only inside a projectile's "impact" list).

const HAND_M := 1.4
const CHEST_M := 1.1
## How long an arrow's streak is, in metres, at size 1.
const TRAIL_M := 1.0

static var _zone_shader: Shader
static var _cone_shader: Shader
static var _crack_shader: Shader
static var _glyph_shader: Shader

var _recipe: Dictionary = {}
var _level := 1
var _caster: Node3D
var _from := Vector3.ZERO
var _target := Vector3.ZERO
var _targets: Array = []
var _forward := Vector3.FORWARD
## Parts waiting to start: [start time, part, anchor or null].
var _pending: Array = []
## Parts running: [start time, updater]. An updater takes the part's own time and returns false
## once the part has finished.
var _running: Array = []


## Plays `recipe` at `level` 1-5 from `caster` at `target`; `targets` for parts placed "each".
func play(recipe: Dictionary, level: int, caster: Node3D, target: Vector3, targets: Array = []) -> void:
	_recipe = recipe
	_level = clampi(level, 1, 5)
	_caster = caster
	_from = caster.global_position
	_target = target
	_targets = targets if not targets.is_empty() else [target]
	var flat := Vector3(target.x - _from.x, 0, target.z - _from.z)
	_forward = flat.normalized() if flat.length() > 0.1 else -caster.global_basis.z
	# The recipe's colour for this level stands in for a level table of one row.
	_begin({1: {"glow": _pick(recipe["glow"])}}, 1, _from, Color(0, 0, 0, 0))
	for part: Dictionary in recipe["parts"]:
		_schedule(part, 0.0, null)


func _process(delta: float) -> void:
	if _recipe.is_empty():
		return
	_age += delta
	for p: Array in _pending.duplicate():
		if _age >= float(p[0]):
			_pending.erase(p)
			_start(p[1], p[0], p[2])
	for r: Array in _running.duplicate():
		if not (r[1] as Callable).call(_age - float(r[0])):
			_running.erase(r)
	var shake: Array = _recipe.get("shake", [0, 0, 0, 0, 0])
	var at: float = _recipe.get("impact_s", 0.0)
	_shake(float(shake[_level - 1]) * _fade(_age, at, 0.3) if _age >= at else 0.0)
	var dim: Array = _recipe.get("dim", [0, 0, 0, 0, 0])
	_dim_sun(float(dim[_level - 1]) * clampf(1.0 - absf(_age - at - 0.1) / 0.45, 0.0, 1.0))
	if _pending.is_empty() and _running.is_empty() and _age > at + 0.5:
		queue_free()


## The value of `value` for this level: itself, or its entry for the level if it lists five.
func _pick(value: Variant) -> Variant:
	if value is Array and (value as Array).size() == 5:
		return value[_level - 1]
	return value


func _val(part: Dictionary, key: String, default: Variant) -> Variant:
	return _pick(part.get(key, default))


## Queues `part` to start `offset` seconds from now plus its own delay, if the level has it.
func _schedule(part: Dictionary, offset: float, anchor: Variant) -> void:
	if _level < int(part.get("from", 1)) or _level > int(part.get("until", 5)):
		return
	var start := _age + offset + float(_val(part, "delay", 0.0))
	if str(part.get("at", "caster")) == "each" and anchor == null:
		for target: Vector3 in _targets:
			_pending.append([start, part, target])
	else:
		_pending.append([start, part, anchor])


## Where `part` goes: its anchor, or the place its "at" names.
func _where(part: Dictionary, anchor: Variant) -> Vector3:
	if anchor is Vector3:
		return anchor
	match str(part.get("at", "caster")):
		"target":
			return _target
		"front":
			return _caster_at() + _forward * float(_val(part, "ahead", 2.0))
	return _caster_at()


func _caster_at() -> Vector3:
	return _caster.global_position if is_instance_valid(_caster) else _from


func _tint(part: Dictionary) -> Color:
	var t: Variant = part.get("tint", null)
	if t is Color:
		return t
	if t is Array:
		return _pick(t)
	return color.lerp(CORE, float(part.get("whiten", 0.0)))


func _start(part: Dictionary, start: float, anchor: Variant) -> void:
	var at := _where(part, anchor)
	var updater: Callable
	match str(part["part"]):
		"slash": updater = _slash(part, at)
		"ring": updater = _ring(part, at)
		"zone": updater = _zone(part, at)
		"puffs": updater = _puff_part(part, at)
		"sparks": updater = _sparks(part, at)
		"shell": updater = _shell(part, at)
		"beam": updater = _beam(part, at)
		"projectile": updater = _projectile(part, at)
		"cone": updater = _cone(part, at)
		"dash": updater = _dash(part, at)
		"glyph": updater = _glyph(part, at)
		"cracks": updater = _cracks(part, at)
		"orbit": updater = _orbit(part, at)
		"light": updater = _light(part, at)
		_: return
	_running.append([start, updater])


## Keeps `node` on the caster (raised by `lift`) when the part follows, until the caster is gone.
func _follow(part: Dictionary, node: Node3D, lift: float) -> void:
	if part.get("follow", false) and is_instance_valid(_caster):
		node.global_position = _caster.global_position + Vector3.UP * lift


## A blade's arc: a glowing crescent swept round the anchor in "dur" seconds, then fading.
## "roll" tilts its plane (0 a level sweep, 90 an upright chop), "yaw" turns where it starts,
## "spin" sweeps whole turns (a spinning attack), "mirror" sweeps the other way.
func _slash(part: Dictionary, at: Vector3) -> Callable:
	var node := _mesh_node()
	var radius: float = _val(part, "radius", 1.8)
	var sweep := deg_to_rad(float(_val(part, "sweep", 150.0)))
	var spin: float = _val(part, "spin", 0.0)
	if spin > 0.0:
		sweep = TAU * spin
	var width: float = _val(part, "width", 0.5)
	var dur: float = _val(part, "dur", 0.18)
	var fade: float = _val(part, "fade", 0.25)
	var height: float = _val(part, "height", 1.1)
	var trail := deg_to_rad(float(_val(part, "trail", 120.0)))
	var side := -1.0 if part.get("mirror", false) else 1.0
	var start := deg_to_rad(float(_val(part, "yaw", 0.0))) - side * sweep / 2.0
	var tint := _tint(part)
	var plane := Basis.looking_at(_forward, Vector3.UP) * Basis(Vector3(0, 0, -1), deg_to_rad(float(_val(part, "roll", 0.0))))
	return func(t: float) -> bool:
		var centre := (_caster_at() if part.get("follow", false) else at) + Vector3.UP * height
		var head: float = start + side * sweep * clampf(t / dur, 0.0, 1.0)
		var tail: float = maxf(start * side, head * side - trail) * side
		var strength := _fade(t, dur, fade)
		var mesh := ImmediateMesh.new()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _solid_material())
		var steps := 24
		var edge := PackedVector3Array()
		for i in steps + 1:
			var k := float(i) / steps
			var a: float = lerpf(tail, head, k)
			var out := plane * Vector3(sin(a), 0, -cos(a))
			var thick := width * k * (1.2 - 0.2 * k)
			var c := tint.lerp(CORE, k * k * 0.6) * Color(1, 1, 1, strength * (0.3 + 0.7 * k))
			mesh.surface_set_color(c)
			mesh.surface_add_vertex(centre + out * radius)
			mesh.surface_set_color(c * Color(1, 1, 1, 0.45))
			mesh.surface_add_vertex(centre + out * (radius - thick))
			if k > 0.3:
				edge.append(centre + out * radius)
		mesh.surface_end()
		# The blade's edge: a bright line along the front of the arc, so it reads from afar.
		if edge.size() > 1:
			_ribbon(mesh, edge, width * 0.22, tint.lerp(CORE, 0.5) * Color(1, 1, 1, strength), true)
			_ribbon(mesh, edge, width * 0.08, CORE * Color(1, 1, 1, strength))
		node.mesh = mesh
		if t > dur + fade:
			node.queue_free()
			return false
		return true


## A ring spreading across the ground to "radius" in "dur" seconds.
func _ring(part: Dictionary, at: Vector3) -> Callable:
	var radius: float = _val(part, "radius", 4.0)
	var dur: float = _val(part, "dur", 0.5)
	var node := _flat(at, radius * 2.2, _ring_material(_tint(part), float(_val(part, "crackle", 0.0))), 0.03 + _rng.randf() * 0.01)
	var mat := node.material_override as ShaderMaterial
	mat.set_shader_parameter("width", _val(part, "width", 0.07))
	return func(t: float) -> bool:
		var spread := clampf(t / dur, 0.0, 1.0)
		_follow(part, node, 0.03)
		mat.set_shader_parameter("radius", (1.0 - pow(1.0 - spread, 2.2)) / 1.1)
		mat.set_shader_parameter("fade", 1.0 - spread)
		mat.set_shader_parameter("time", _age)
		if spread >= 1.0:
			node.queue_free()
			return false
		return true


## A circle of power on the ground: a soft fill, a bright edge and runes turning round it, held
## for "dur" seconds.
func _zone(part: Dictionary, at: Vector3) -> Callable:
	var radius: float = _val(part, "radius", 5.0)
	var dur: float = _val(part, "dur", 2.0)
	var node := _flat(at, radius * 2.0, _zone_material(_tint(part), float(_val(part, "fill", 0.25))), 0.04)
	var mat := node.material_override as ShaderMaterial
	return func(t: float) -> bool:
		_follow(part, node, 0.04)
		mat.set_shader_parameter("fade", clampf(t / 0.2, 0.0, 1.0) * _fade(t, dur, 0.4))
		mat.set_shader_parameter("time", t)
		if t > dur + 0.4:
			node.queue_free()
			return false
		return true


## Soft puffs: "kind" glow (the skill's colour), smoke, dust, water, mist or blood; a burst, or
## spread over "emit" seconds; from a point, a "ring" or a "sphere" of "radius"; moving "dir" up,
## out, down or forward.
func _puff_part(part: Dictionary, at: Vector3) -> Callable:
	var count := int(_val(part, "count", 20))
	var life: float = _val(part, "life", 0.8)
	var puffs := _puffs(at + Vector3.UP * float(_val(part, "height", 0.5)), count, life, _puff_ramp(part))
	var size: float = _val(part, "size", 0.6)
	var speed: float = _val(part, "speed", 2.0)
	puffs.scale_amount_min = size * 0.6
	puffs.scale_amount_max = size * 1.2
	puffs.initial_velocity_min = speed * 0.5
	puffs.initial_velocity_max = speed
	puffs.spread = 180.0
	puffs.gravity = Vector3(0, float(_val(part, "rise", 1.0)), 0)
	match str(_val(part, "dir", "out")):
		"up":
			puffs.direction = Vector3.UP
			puffs.spread = 20.0
		"down":
			puffs.direction = Vector3.DOWN
			puffs.spread = 15.0
		"forward":
			puffs.direction = _forward
			puffs.spread = float(_val(part, "spread", 25.0))
		"out":
			puffs.flatness = 0.7
	match str(_val(part, "shape", "point")):
		"ring":
			puffs.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
			puffs.emission_ring_axis = Vector3.UP
			puffs.emission_ring_radius = float(_val(part, "radius", 1.0))
			puffs.emission_ring_inner_radius = float(_val(part, "radius", 1.0)) * 0.85
			puffs.emission_ring_height = 0.2
		"sphere":
			puffs.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			puffs.emission_sphere_radius = float(_val(part, "radius", 1.0))
	var emit: float = _val(part, "emit", 0.0)
	if emit > 0.0:
		puffs.one_shot = false
		puffs.explosiveness = 0.0
	puffs.emitting = true
	var lift: float = _val(part, "height", 0.5)
	return func(t: float) -> bool:
		_follow(part, puffs, lift)
		if emit > 0.0 and t > emit:
			puffs.emitting = false
		if t > maxf(emit, 0.0) + life + 0.1:
			puffs.queue_free()
			return false
		return true


func _puff_ramp(part: Dictionary) -> Gradient:
	var c := _tint(part)
	match str(_val(part, "kind", "glow")):
		"smoke":
			return _ramp([[0.0, Color(0.2, 0.18, 0.17, 0.0)], [0.15, Color(0.25, 0.23, 0.21, 0.5)], [1.0, Color(0.45, 0.44, 0.43, 0.0)]])
		"dust":
			return _ramp([[0.0, Color(0.55, 0.47, 0.36, 0.0)], [0.15, Color(0.6, 0.52, 0.4, 0.55)], [1.0, Color(0.7, 0.64, 0.55, 0.0)]])
		"water":
			return _ramp([[0.0, Color(0.85, 0.95, 1.0, 0.9)], [0.3, Color(0.35, 0.7, 0.95, 0.75)], [1.0, Color(0.3, 0.6, 0.9, 0.0)]])
		"mist":
			var m := c.lerp(CORE, 0.6)
			return _ramp([[0.0, Color(m.r, m.g, m.b, 0.0)], [0.2, Color(m.r, m.g, m.b, 0.5)], [1.0, Color(m.r, m.g, m.b, 0.0)]])
	return _ramp([[0.0, c.lerp(CORE, 0.7)], [0.3, c * Color(1, 1, 1, 0.85)], [1.0, Color(c.r, c.g, c.b, 0.0)]])


func _sparks(part: Dictionary, at: Vector3) -> Callable:
	var sparks := _spark_burst(at + Vector3.UP * float(_val(part, "height", 0.8)), int(_val(part, "count", 30)), float(_val(part, "power", 1.0)), _tint(part).lerp(CORE, 0.5))
	sparks.emitting = true
	var life := sparks.lifetime
	return func(t: float) -> bool:
		if t > life + 0.1:
			sparks.queue_free()
			return false
		return true


## A shell of light: "swell" grows to "radius" and fades (a burst or dome); "hold" rises, stays
## for "dur" and fades (a ward round the caster). "edge" lights its rim, else its middle;
## "squash" flattens it into a dome.
func _shell(part: Dictionary, at: Vector3) -> Callable:
	var radius: float = _val(part, "radius", 2.0)
	var dur: float = _val(part, "dur", 0.5)
	var lift: float = _val(part, "height", 0.0)
	var squash: float = _val(part, "squash", 1.0)
	var node := _ball(at + Vector3.UP * lift, 1.0, _shell_material(_tint(part), part.get("edge", true), float(_val(part, "gain", 1.3))), 24)
	var mat := node.material_override as ShaderMaterial
	var hold := str(_val(part, "mode", "swell")) == "hold"
	return func(t: float) -> bool:
		_follow(part, node, lift)
		var r := radius
		var fade := 0.0
		if hold:
			var rise := clampf(t / 0.2, 0.0, 1.0)
			r = radius * (0.6 + 0.4 * rise)
			fade = rise * _fade(t, dur, 0.3) * (0.85 + 0.15 * sin(t * 6.0))
		else:
			var swell := clampf(t / dur, 0.0, 1.0)
			r = radius * (0.2 + 0.8 * (1.0 - pow(1.0 - swell, 3.0)))
			fade = 1.0 - swell
		node.scale = Vector3(r, r * squash, r)
		mat.set_shader_parameter("fade", fade)
		if t > dur + (0.3 if hold else 0.0):
			node.queue_free()
			return false
		return true


## A column of light rising from the anchor, "radius" wide and "height" tall, for "dur".
func _beam(part: Dictionary, at: Vector3) -> Callable:
	var tube := CylinderMesh.new()
	var radius: float = _val(part, "radius", 0.8)
	var height: float = _val(part, "height", 8.0)
	var dur: float = _val(part, "dur", 0.8)
	tube.top_radius = radius * 0.6
	tube.bottom_radius = radius
	tube.height = height
	tube.radial_segments = 16
	tube.cap_top = false
	tube.cap_bottom = false
	var node := _mesh_node()
	node.mesh = tube
	node.position = at + Vector3.UP * height / 2.0
	node.material_override = _shell_material(_tint(part), false, float(_val(part, "gain", 1.0)), true)
	var mat := node.material_override as ShaderMaterial
	return func(t: float) -> bool:
		_follow(part, node, height / 2.0)
		var rise := clampf(t / 0.25, 0.0, 1.0)
		node.scale = Vector3(0.6 + 0.4 * rise, rise, 0.6 + 0.4 * rise)
		mat.set_shader_parameter("fade", rise * _fade(t, dur * 0.5, dur * 0.5))
		if t > dur:
			node.queue_free()
			return false
		return true


## Things thrown or shot from the caster's hand: "kind" arrow (a thin bright streak), orb (a
## glowing ball) or wave (a curling wall of water or light). "count" of them, spread over "fan"
## degrees or one each at the targets ("each_target"), "stagger" seconds apart, flying at "speed"
## with an "arc" of that many metres. Each runs its "impact" parts where it lands.
func _projectile(part: Dictionary, _at: Vector3) -> Callable:
	var kind := str(_val(part, "kind", "arrow"))
	var count := int(_val(part, "count", 1))
	var fan := deg_to_rad(float(_val(part, "fan", 0.0)))
	var stagger: float = _val(part, "stagger", 0.0)
	var speed: float = _val(part, "speed", 30.0)
	var size: float = _val(part, "size", 1.0)
	var arc: float = _val(part, "arc", 0.3)
	var tint := _tint(part)
	var shots: Array = []
	for i in count:
		var aim: Vector3
		if part.get("each_target", false):
			aim = _targets[i % _targets.size()]
		else:
			var spread := 0.0 if count == 1 or fan <= 0.0 else lerpf(-fan / 2.0, fan / 2.0, float(i) / (count - 1))
			var reach := _from.distance_to(_target)
			aim = _caster_at() + _forward.rotated(Vector3.UP, spread) * reach
			aim.y = _target.y
		var from := _caster_at() + Vector3.UP * HAND_M + _forward * 0.4
		var to := aim + Vector3.UP * CHEST_M
		var node := _mesh_node()
		if kind == "orb":
			node.mesh = SphereMesh.new()
			(node.mesh as SphereMesh).radius = 0.25 * size
			(node.mesh as SphereMesh).height = 0.5 * size
			node.material_override = _material(tint.lerp(CORE, 0.4), true)
		node.visible = false
		shots.append({"from": from, "to": to, "start": stagger * i, "flight": from.distance_to(to) / speed, "node": node, "landed": false})
	var impacts: Array = part.get("impact", [])
	var last: float = stagger * (count - 1) + 3.0
	return func(t: float) -> bool:
		var flying := false
		for s: Dictionary in shots:
			if s["landed"]:
				continue
			var local: float = t - float(s["start"])
			var node: MeshInstance3D = s["node"]
			if local < 0.0:
				flying = true
				continue
			var k := clampf(local / float(s["flight"]), 0.0, 1.0)
			if k < 1.0:
				flying = true
				var pos: Vector3 = (s["from"] as Vector3).lerp(s["to"], k) + Vector3.UP * sin(k * PI) * arc
				var trail := TRAIL_M * size / maxf((s["from"] as Vector3).distance_to(s["to"]), 1.0)
				var back: Vector3 = (s["from"] as Vector3).lerp(s["to"], maxf(k - trail, 0.0))
				node.visible = true
				if kind == "orb":
					node.position = pos
				else:
					_draw_shot(node, kind, back, pos, size, tint)
			else:
				s["landed"] = true
				node.queue_free()
				for impact: Dictionary in impacts:
					_schedule(impact, 0.0, s["to"] - Vector3.UP * CHEST_M)
		return flying and t < last


## One shot in flight between `back` and `front`: an arrow's streak, or a wave's curling wall.
func _draw_shot(node: MeshInstance3D, kind: String, back: Vector3, front: Vector3, size: float, tint: Color) -> void:
	var mesh := ImmediateMesh.new()
	if kind == "wave":
		var dir := (front - back).normalized()
		var side := dir.cross(Vector3.UP).normalized()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _solid_material())
		for i in 13:
			var k := float(i) / 12.0
			var across := side * (k - 0.5) * 2.4 * size
			var curl := 0.25 * sin(k * PI)
			var base := front + across - Vector3.UP * (CHEST_M - 0.05) - dir * curl
			mesh.surface_set_color(tint * Color(1, 1, 1, 0.75))
			mesh.surface_add_vertex(base)
			mesh.surface_set_color(tint.lerp(CORE, 0.7) * Color(1, 1, 1, 0.9))
			mesh.surface_add_vertex(base + Vector3.UP * 1.4 * size * (0.7 + 0.3 * sin(k * PI)) + dir * 0.3)
		mesh.surface_end()
	else:
		var path := PackedVector3Array([back, back.lerp(front, 0.6), front])
		_ribbon(mesh, path, 0.16 * size, tint * Color(1, 1, 1, 0.5), true)
		_ribbon(mesh, path, 0.05 * size, CORE)
	node.mesh = mesh


## A fan of light across the ground (or at chest height with "height"), "angle" degrees wide and
## "range" metres long, sweeping out in "dur" seconds.
func _cone(part: Dictionary, at: Vector3) -> Callable:
	var reach: float = _val(part, "range", 5.0)
	var node := _quad(Vector2(reach * 2.0, reach * 2.0), _cone_material(_tint(part), float(_val(part, "angle", 60.0))))
	node.position = at + Vector3.UP * float(_val(part, "height", 0.05))
	node.basis = Basis.looking_at(_forward, Vector3.UP) * Basis(Vector3.RIGHT, -PI / 2)
	var mat := node.material_override as ShaderMaterial
	var dur: float = _val(part, "dur", 0.4)
	return func(t: float) -> bool:
		var spread := clampf(t / dur, 0.0, 1.0)
		mat.set_shader_parameter("reach", 1.0 - pow(1.0 - spread, 2.0))
		mat.set_shader_parameter("fade", _fade(t, dur * 0.6, dur * 0.8))
		if t > dur * 1.4:
			node.queue_free()
			return false
		return true


## A rush between two places: bright streaks along the way from the caster to the target, or
## "back" metres away from it (a backflip), lifting by "arc" metres, drawn over "dur" seconds.
func _dash(part: Dictionary, at: Vector3) -> Callable:
	var start := at
	var finish := _target - _forward * 1.2
	var back: float = _val(part, "back", 0.0)
	if back > 0.0:
		finish = at - _forward * back
	var arc: float = _val(part, "arc", 0.0)
	var dur: float = _val(part, "dur", 0.3)
	var lines := int(_val(part, "lines", 5))
	var node := _mesh_node()
	var offsets: Array[Vector3] = []
	for i in lines:
		offsets.append(Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(0.3, 1.7), 0))
	var side := _forward.cross(Vector3.UP).normalized()
	var tint := _tint(part)
	return func(t: float) -> bool:
		var head := clampf(t / dur, 0.0, 1.0)
		var tail := clampf((t - dur * 0.5) / dur, 0.0, 1.0)
		var mesh := ImmediateMesh.new()
		for o: Vector3 in offsets:
			var path := PackedVector3Array()
			for i in 9:
				var k := lerpf(tail, head, i / 8.0)
				path.append(start.lerp(finish, k) + Vector3.UP * (sin(k * PI) * arc + o.y) + side * o.x)
			_ribbon(mesh, path, 0.12, tint * Color(1, 1, 1, 0.55 * (1.0 - tail)), true)
			_ribbon(mesh, path, 0.03, CORE * Color(1, 1, 1, 1.0 - tail))
		node.mesh = mesh
		if tail >= 1.0:
			node.queue_free()
			return false
		return true


## A sign over a head: "stars" circling (dazed), an "eye", a "mark" (taunted), a "plus" (healed)
## or a "sigil", "height" metres up, for "dur" seconds.
func _glyph(part: Dictionary, at: Vector3) -> Callable:
	var kind := str(_val(part, "kind", "sigil"))
	var height: float = _val(part, "height", 2.3)
	var dur: float = _val(part, "dur", 1.5)
	var size: float = _val(part, "size", 0.8)
	var tint := _tint(part)
	var nodes: Array[MeshInstance3D] = []
	if kind == "stars":
		for i in 4:
			nodes.append(_ball(at, 0.07 * size / 0.8, _material(tint.lerp(CORE, 0.4), true), 8))
	else:
		nodes.append(_quad(Vector2.ONE * size, _glyph_material(tint, ["eye", "mark", "plus", "sigil"].find(kind))))
	return func(t: float) -> bool:
		var centre := (_caster_at() if part.get("follow", false) else at) + Vector3.UP * height
		var fade := clampf(t / 0.15, 0.0, 1.0) * _fade(t, dur, 0.3)
		if kind == "stars":
			for i in nodes.size():
				var a := t * 5.0 + TAU * i / nodes.size()
				nodes[i].position = centre + Vector3(cos(a), 0.1 * sin(a * 2.0), sin(a)) * 0.45 * size / 0.8
				nodes[i].scale = Vector3.ONE * fade
		else:
			var node := nodes[0]
			var camera := get_viewport().get_camera_3d()
			node.position = centre + Vector3.UP * 0.1 * sin(t * 4.0)
			if camera != null:
				node.look_at(camera.global_position, Vector3.UP, true)
			(node.material_override as ShaderMaterial).set_shader_parameter("fade", fade)
			(node.material_override as ShaderMaterial).set_shader_parameter("time", t)
		if t > dur + 0.3:
			for node in nodes:
				node.queue_free()
			return false
		return true


## Glowing cracks splitting the ground ahead of the anchor, "length" metres, cooling over "dur".
func _cracks(part: Dictionary, at: Vector3) -> Callable:
	var length: float = _val(part, "length", 6.0)
	var width: float = _val(part, "width", 1.6)
	var node := _quad(Vector2(width, length), _crack_material(_tint(part)))
	node.basis = Basis.looking_at(_forward, Vector3.UP) * Basis(Vector3.RIGHT, -PI / 2)
	node.position = at + _forward * (length / 2.0 + 0.5) + Vector3.UP * 0.035
	var mat := node.material_override as ShaderMaterial
	var dur: float = _val(part, "dur", 1.2)
	return func(t: float) -> bool:
		mat.set_shader_parameter("reach", clampf(t / 0.2, 0.0, 1.0))
		mat.set_shader_parameter("glow", _fade(t, 0.1, dur))
		if t > dur + 0.1:
			node.queue_free()
			return false
		return true


## Motes of light circling the anchor at "radius", "count" of them, for "dur" seconds.
func _orbit(part: Dictionary, at: Vector3) -> Callable:
	var count := int(_val(part, "count", 6))
	var radius: float = _val(part, "radius", 1.0)
	var dur: float = _val(part, "dur", 2.0)
	var height: float = _val(part, "height", 1.0)
	var motes: Array[MeshInstance3D] = []
	for i in count:
		motes.append(_ball(at, 0.07 * float(_val(part, "size", 1.0)), _material(_tint(part).lerp(CORE, 0.5), true), 8))
	return func(t: float) -> bool:
		var centre := (_caster_at() if part.get("follow", false) else at) + Vector3.UP * height
		var grow := clampf(t / 0.2, 0.0, 1.0) * _fade(t, dur, 0.3)
		for i in count:
			var a := t * 2.5 + TAU * i / count
			motes[i].position = centre + Vector3(cos(a) * radius, 0.4 * sin(a * 1.5 + i), sin(a) * radius) * grow
		if t > dur + 0.3:
			for mote in motes:
				mote.queue_free()
			return false
		return true


func _light(part: Dictionary, at: Vector3) -> Callable:
	var flash := OmniLight3D.new()
	flash.light_color = _tint(part).lerp(CORE, 0.3)
	flash.omni_range = _val(part, "range", 8.0)
	flash.position = at + Vector3.UP * 1.5
	add_child(flash)
	var energy: float = _val(part, "energy", 6.0)
	var dur: float = _val(part, "dur", 0.3)
	return func(t: float) -> bool:
		flash.light_energy = energy * _fade(t, 0.0, dur)
		if t > dur:
			flash.queue_free()
			return false
		return true


func _zone_material(tint: Color, fill: float) -> ShaderMaterial:
	if _zone_shader == null:
		_zone_shader = Shader.new()
		_zone_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
uniform float fill = 0.25;
uniform float fade = 0.0;
uniform float time = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float edge = 1.0 - smoothstep(0.0, 0.03, abs(r - 0.94));
	float inner = 1.0 - smoothstep(0.0, 0.015, abs(r - 0.8));
	// Rune marks turning between the two circles, and a slow pulse through the fill.
	float ticks = step(0.75, fract((a + time * 0.8) * 16.0 / 6.28318)) * step(0.82, r) * step(r, 0.92);
	float pulse = 0.5 + 0.5 * sin(r * 12.0 - time * 3.0);
	float body = (1.0 - smoothstep(0.85, 0.95, r)) * fill * (0.7 + 0.3 * pulse);
	ALBEDO = mix(tint, vec3(1.0), edge * 0.5 + ticks * 0.3);
	ALPHA = clamp(edge + inner * 0.6 + ticks * 0.8 + body, 0.0, 1.0) * fade;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _zone_shader
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("fill", fill)
	return m


func _cone_material(tint: Color, angle: float) -> ShaderMaterial:
	if _cone_shader == null:
		_cone_shader = Shader.new()
		_cone_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
uniform float half_angle = 0.5;
uniform float reach = 0.0;
uniform float fade = 1.0;
void fragment() {
	// The quad's centre is the caster; the fan opens towards the quad's top edge.
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float r = length(p);
	float a = abs(atan(p.x, p.y));
	float inside = (1.0 - smoothstep(half_angle - 0.05, half_angle, a)) * step(0.0, p.y);
	float front = 1.0 - smoothstep(0.0, 0.06, abs(r - reach));
	float body = (1.0 - smoothstep(reach - 0.02, reach, r)) * (0.25 + 0.5 * r / max(reach, 0.01));
	ALBEDO = mix(tint, vec3(1.0), front * 0.7);
	ALPHA = clamp(inside * (body * 0.6 + front), 0.0, 1.0) * fade;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _cone_shader
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("half_angle", deg_to_rad(angle) / 2.0)
	return m


func _crack_material(tint: Color) -> ShaderMaterial:
	if _crack_shader == null:
		_crack_shader = Shader.new()
		_crack_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
uniform float reach = 0.0;
uniform float glow = 1.0;
float hash(float n) { return fract(sin(n) * 43758.5453); }
void fragment() {
	// One jagged split running the quad's length, with short branches, opening as "reach" grows.
	float along = 1.0 - UV.y;
	float x = UV.x * 2.0 - 1.0;
	float wander = 0.18 * sin(along * 23.0) + 0.1 * sin(along * 57.0 + 1.3);
	float split = 1.0 - smoothstep(0.0, 0.05 + 0.04 * (1.0 - along), abs(x - wander));
	float cell = floor(along * 9.0);
	float branch_at = (cell + 0.5) / 9.0;
	float side = hash(cell) > 0.5 ? 1.0 : -1.0;
	float bx = wander + side * (along - branch_at) * 3.0;
	float branch = (1.0 - smoothstep(0.0, 0.04, abs(x - bx))) * step(branch_at, along) * step(along, branch_at + 0.08) * step(0.35, hash(cell + 3.0));
	float shown = step(along, reach);
	float c = max(split, branch) * shown;
	ALBEDO = mix(tint, vec3(1.0), c * 0.6) * (0.4 + 0.6 * glow);
	ALPHA = clamp(c * (0.3 + 0.9 * glow), 0.0, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = _crack_shader
	m.set_shader_parameter("tint", tint)
	return m


## Signs: 0 an eye, 1 a mark (a bar and a dot), 2 a plus, 3 a sigil (a ring with a star).
func _glyph_material(tint: Color, kind: int) -> ShaderMaterial:
	if _glyph_shader == null:
		_glyph_shader = Shader.new()
		_glyph_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
uniform int kind = 3;
uniform float fade = 0.0;
uniform float time = 0.0;
float line(float d, float w) { return 1.0 - smoothstep(w, w + 0.04, d); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float v = 0.0;
	if (kind == 0) {
		// An eye: an almond outline, an iris ring and a pupil.
		float lid = abs(abs(p.y) - (1.0 - p.x * p.x) * 0.45);
		v = max(line(lid, 0.05) * step(abs(p.x), 0.95), line(abs(r - 0.28), 0.05));
		v = max(v, 1.0 - smoothstep(0.1, 0.14, r));
	} else if (kind == 1) {
		v = max(line(abs(p.x), 0.1) * step(-0.1, p.y) * step(p.y, 0.85), 1.0 - smoothstep(0.12, 0.16, length(p - vec2(0.0, -0.45))));
	} else if (kind == 2) {
		v = max(line(abs(p.x), 0.14) * step(abs(p.y), 0.7), line(abs(p.y), 0.14) * step(abs(p.x), 0.7));
	} else {
		float a = atan(p.y, p.x) + time;
		float star = abs(cos(a * 2.5)) * 0.35 + 0.25;
		v = max(line(abs(r - 0.8), 0.04), line(abs(r - star), 0.04));
	}
	ALBEDO = mix(tint, vec3(1.0), 0.35);
	ALPHA = v * fade;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _glyph_shader
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("kind", kind)
	return m
