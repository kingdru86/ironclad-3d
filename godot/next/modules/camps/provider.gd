extends RefCounted

const Ember = preload("res://materials/ember.gd")
## Camps (client): draws the bandit camps the server's combat-camps part reports with combat's
## "ready" message (event "combat.ready", field "camps": [{"id", "name", "p": [x, z]}]).
##
## Each camp gets two tents, a lit campfire, supply crates, a banner in the camp's own colour, a
## ring of palisade sections with a gap facing town, and spiked barricades either side of the gap.
## Props come from props/<name>.glb; a missing file is skipped. Scenery only: no collisions, no
## rules (the bandits and raids are all on the server).
##
## Switched off, or on leaving the game, the camps are removed.

const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const PROPS := "res://modules/camps/props/%s.glb"
## Palisade ring: radius (m), sections, and how many are left out for the gate.
const RING_M := 13.0
const SECTIONS := 20
const GATE_GAP := 2
## Banner colours, one per camp in turn (the banner cloth's #FEC639 is tinted to these).
const BANNER_COLOURS := [Color("#8e1c1c"), Color("#2c4a8a"), Color("#2f6b2f"), Color("#6b2f6b")]
const BANNER_TRIM := Color("fec639")
## How far scenery is drawn (m).
const DRAW_M := 220.0

## Camp id -> its scenery root.
var drawn: Dictionary = {}
var _events
var _app


func module_enable(manager) -> bool:
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
	return true


func module_disable(_manager_arg) -> bool:
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	clear()
	return true


func app_tick(_delta: float, app) -> void:
	_app = app
	if app.screen != ScreenIds.Screen.GAME and not drawn.is_empty():
		clear()


func _on_event(topic: String, payload: Dictionary) -> void:
	if topic == "combat.ready" and payload.get("camps") is Array:
		show_camps(payload["camps"])


## Draws every camp in `list` that is not drawn yet. Bad rows are skipped.
func show_camps(list: Array) -> void:
	if _app == null or _app.get("world_root") == null:
		return
	for row in list:
		if not (row is Dictionary and row.get("p") is Array and (row["p"] as Array).size() == 2):
			continue
		var id := str(row.get("id", "")).left(32)
		if id.is_empty() or drawn.has(id):
			continue
		var at := Vector3(float(row["p"][0]), 0.0, float(row["p"][1]))
		var camp := build_camp(at, BANNER_COLOURS[drawn.size() % BANNER_COLOURS.size()])
		camp.name = "Camp_" + id
		_app.world_root.add_child(camp)
		drawn[id] = camp


func clear() -> void:
	for camp in drawn.values():
		if is_instance_valid(camp):
			camp.queue_free()
	drawn.clear()


## One camp's scenery around `center`, its gate facing the town (the world origin).
static func build_camp(center: Vector3, banner_colour: Color) -> Node3D:
	var camp := Node3D.new()
	camp.position = center
	# Face the gate toward town: local -Z points at the origin.
	camp.rotation.y = atan2(center.x, center.z)
	_place(camp, "campfire", Vector3.ZERO, 0.0)
	_fire(camp)
	_place(camp, "tent", Vector3(-5.5, 0, 3.0), deg_to_rad(20))
	_place(camp, "tent", Vector3(5.0, 0, 4.0), deg_to_rad(-25))
	_place(camp, "crates", Vector3(2.5, 0, 7.5), deg_to_rad(10))
	_place(camp, "crates", Vector3(-8.0, 0, -2.0), deg_to_rad(80))
	var banner := _place(camp, "banner", Vector3(0, 0, 6.5), 0.0)
	if banner != null:
		_tint(banner, BANNER_TRIM, banner_colour)
	for index in SECTIONS:
		# The gap is centred on -Z (toward town).
		var angle := TAU * (index + 0.5) / SECTIONS
		if absf(wrapf(angle, -PI, PI)) < TAU * GATE_GAP * 0.5 / SECTIONS:
			continue
		var spot := Vector3(sin(angle), 0, cos(angle)) * -RING_M
		_place(camp, "palisade", spot, angle)
	for side: float in [-1.0, 1.0]:
		_place(camp, "spike_barricade", Vector3(side * 3.2, 0, -RING_M - 1.5), deg_to_rad(15) * side)
	return camp


## One prop, or null when its file is missing.
static func _place(camp: Node3D, prop: String, at: Vector3, yaw: float) -> Node3D:
	var path := PROPS % prop
	if not ResourceLoader.exists(path):
		return null
	var scene: Variant = load(path)
	if not scene is PackedScene:
		return null
	var node: Node3D = scene.instantiate()
	node.position = at
	node.rotation.y = yaw
	for mesh: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
		mesh.visibility_range_end = DRAW_M
	camp.add_child(Ember.imported(node))
	return node


## The campfire's flames and light: an unshaded flickering cone and a warm light.
static func _fire(camp: Node3D) -> void:
	var flame := MeshInstance3D.new()
	flame.name = "Flame"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.35
	cone.height = 0.9
	flame.mesh = cone
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(1.0, 0.55, 0.15, 0.85)
	flame.material_override = glow
	flame.position.y = 0.6
	flame.visibility_range_end = DRAW_M
	camp.add_child(flame)
	var light := OmniLight3D.new()
	light.name = "FireLight"
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 1.6
	light.omni_range = 9.0
	light.position.y = 1.0
	light.distance_fade_enabled = true
	light.distance_fade_begin = 100.0
	light.distance_fade_length = 20.0
	camp.add_child(light)


## Repaints vertex colours matching `from` to `to` on every mesh under `node` (the banner cloth).
## Files store colours either as written or linearised, so both spellings are matched and the new
## colour is written the same way.
static func _tint(node: Node3D, from: Color, to: Color) -> void:
	for holder: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var source: Mesh = holder.mesh
		if source == null:
			continue
		var painted := ArrayMesh.new()
		for surface in source.get_surface_count():
			var arrays: Array = source.surface_get_arrays(surface)
			var colours: Variant = arrays[Mesh.ARRAY_COLOR]
			if colours is PackedColorArray:
				for i in (colours as PackedColorArray).size():
					var c: Color = colours[i]
					if _near(c, from):
						colours[i] = to
					elif _near(c, from.srgb_to_linear()):
						colours[i] = to.srgb_to_linear()
				arrays[Mesh.ARRAY_COLOR] = colours
			painted.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays)
			painted.surface_set_material(surface, source.surface_get_material(surface))
		holder.mesh = painted


static func _near(a: Color, b: Color) -> bool:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.03
