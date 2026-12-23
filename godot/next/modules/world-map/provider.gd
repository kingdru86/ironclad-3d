extends RefCounted
## World map (client). Fills Sharktooth Island around Foundry City: the island is 7 x 7 maps of
## 500 m, and this module streams the 3 x 3 around the player (one map built per frame), with
## ground collision, trees, the sea, and the walkable area widened to the whole island.
##
## The land comes from land.gd. The server's world-map module sends the season and its seed on
## the "map" channel ({"op":"map","season","seed"}); the generated outer maps (ring 2 and 3) use
## that seed, so they change only with a new season. The 8 maps around Foundry use a fixed seed:
## they stand in for hand-built maps still to come. Maps another module builds itself (any enabled
## module with built_maps(), such as Foundry West) are left alone.
##
## A label left of the minimap names the region you are in and its danger: Safe, Outskirts,
## Wilds or Deep wilds, rising with distance from Foundry (the server decides gameplay with it).
## Switched off, the island and the label are removed and the old walkable area comes back.

const Land := preload("res://modules/world-map/land.gd")
const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const HudLayout := preload("res://scripts/screens/hud_layout.gd")
const CHANNEL := "map"
## The 8 maps around Foundry always use this seed until they are built by hand.
const OUTSKIRTS_SEED := 1871
const TIERS := ["Safe", "Outskirts", "Wilds", "Deep wilds"]
const ISLAND := Rect2(-Land.HALF_ISLAND, -Land.HALF_ISLAND, Land.HALF_ISLAND * 2.0, Land.HALF_ISLAND * 2.0)

var season := 0
var world_seed := 0
## Map (Vector2i) -> its Node3D, for the maps built now.
var loaded: Dictionary = {}
var world_override = null
var _app
var _world
var _session := -1
var _root: Node3D
var _lands: Dictionary = {}
var _built_by_others: Array = []
var _old_bounds = null
var _label: Label
var _materials: Dictionary = {}


func module_enable(_manager) -> bool:
	return true


func module_disable(_manager) -> bool:
	clear()
	if _world != null:
		_world.unlisten(CHANNEL)
		_world = null
	_session = -1
	return true


func app_tick(_delta: float, app) -> void:
	_app = app
	var world = world_override if world_override != null else _world_provider()
	if world != _world:
		if _world != null:
			_world.unlisten(CHANNEL)
		_world = world
		if _world != null:
			_world.listen(CHANNEL, _message)
	if app.screen != ScreenIds.Screen.GAME or _world == null or not _world.is_online():
		clear()
		_session = -1
		return
	if _session != _world.session:
		_session = _world.session
		_world.send(CHANNEL, {"op": "join"})
	if world_seed == 0 or not is_instance_valid(app.player):
		return
	stream(app.player.global_position)
	_show_place(app.player.global_position)


func _world_provider():
	if _app == null or _app.module_manager.get_state("world-network") != "enabled":
		return null
	return _app.module_manager.provider_of("world-network")


func _message(message: Dictionary) -> void:
	if str(message.get("op", "")) != "map" or not (message.get("seed") is int or message.get("seed") is float):
		return
	var new_seed := int(message["seed"])
	if new_seed == world_seed:
		return
	world_seed = new_seed
	season = int(message.get("season", 1)) if message.get("season") is int or message.get("season") is float else 1
	_lands.erase("season")
	# A new season: the generated outer maps change; the outskirts stay as they are.
	for map: Vector2i in loaded.keys():
		if Land.ring_of(map) >= 2:
			loaded[map].queue_free()
			loaded.erase(map)


# --- streaming ------------------------------------------------------------------

## Keeps the 3 x 3 maps around `where` built (building at most one this call) and frees the rest.
## Returns the map it built, or Vector2i(-1, -1).
func stream(where: Vector3) -> Vector2i:
	if _root == null or not is_instance_valid(_root):
		_setup()
	var here := Land.map_at(where.x, where.z)
	var wanted: Array = []
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var map := Vector2i(here.x + dx, here.y + dy)
			if map.x >= 0 and map.x < Land.GRID and map.y >= 0 and map.y < Land.GRID and not map in _built_by_others:
				wanted.append(map)
	for map: Vector2i in loaded.keys():
		if not map in wanted:
			loaded[map].queue_free()
			loaded.erase(map)
	# Nearest first: the map you stand on, then its sides, then its corners.
	wanted.sort_custom(func(a, b): return (a - here).length_squared() < (b - here).length_squared())
	for map: Vector2i in wanted:
		if not loaded.has(map):
			loaded[map] = _build(map)
			return map
	return Vector2i(-1, -1)


func land_for(map: Vector2i) -> Land:
	var key := "outskirts" if Land.ring_of(map) <= 1 else "season"
	if not _lands.has(key):
		_lands[key] = Land.new(OUTSKIRTS_SEED if key == "outskirts" else world_seed, _built_by_others)
	return _lands[key]


func _setup() -> void:
	_root = Node3D.new()
	_root.name = "IslandMaps"
	_app.world_root.add_child(_root)
	_built_by_others = []
	for id in _app.module_manager.host.ids():
		var provider = _app.module_manager.provider_of(id)
		if provider != null and provider != self and provider.has_method("built_maps") and _app.module_manager.get_state(id) == "enabled":
			_built_by_others.append_array(provider.built_maps())
	_lands.clear()
	# The sea all round the island, just below Foundry's ground.
	var sea := MeshInstance3D.new()
	sea.name = "Sea"
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (Land.HALF_ISLAND * 2.0 + 2000.0)
	sea.mesh = plane
	sea.position.y = Land.SEA_LEVEL
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.06, 0.18, 0.24, 0.9)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness = 0.15
	water.metallic = 0.2
	sea.material_override = water
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(sea)
	# The whole island is walkable while this module runs.
	if is_instance_valid(_app.player) and _old_bounds == null:
		_old_bounds = _app.player.bounds
		_app.player.bounds = ISLAND


func _build(map: Vector2i) -> Node3D:
	var land := land_for(map)
	var holder := Node3D.new()
	holder.name = "Map_%d_%d" % [map.x, map.y]
	var centre := Land.centre_of(map)
	holder.position = Vector3(centre.x, 0.0, centre.y)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = land.mesh_of(map)
	ground.material_override = _material("ground")
	holder.add_child(ground)
	var body := StaticBody3D.new()
	body.name = "Collision"
	var shape := CollisionShape3D.new()
	shape.shape = ground.mesh.create_trimesh_shape()
	body.add_child(shape)
	holder.add_child(body)
	var trees: Dictionary = land.trees_of(map)
	if not trees["spots"].is_empty():
		for part in ["trunk", "crown"]:
			var many := MultiMeshInstance3D.new()
			many.name = "Trees_" + part
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = _tree_part(part, trees["pine"])
			multimesh.instance_count = trees["spots"].size()
			for index in trees["spots"].size():
				multimesh.set_instance_transform(index, trees["spots"][index])
			many.multimesh = multimesh
			holder.add_child(many)
	_root.add_child(holder)
	return holder


func _tree_part(part: String, pine: bool) -> Mesh:
	if part == "trunk":
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.18
		trunk.bottom_radius = 0.28
		trunk.height = 3.0
		trunk.radial_segments = 6
		trunk.rings = 1
		trunk.material = _material("trunk")
		var lifted := ArrayMesh.new()
		var arrays := trunk.get_mesh_arrays()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in points.size():
			points[i].y += 1.5
		arrays[Mesh.ARRAY_VERTEX] = points
		lifted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		lifted.surface_set_material(0, _material("trunk"))
		return lifted
	var crown: PrimitiveMesh = CylinderMesh.new() if pine else SphereMesh.new()
	if pine:
		crown.top_radius = 0.0
		crown.bottom_radius = 2.0
		crown.height = 6.0
		crown.radial_segments = 7
		crown.rings = 1
	else:
		crown.radius = 2.4
		crown.height = 4.0
		crown.radial_segments = 8
		crown.rings = 4
	var shifted := ArrayMesh.new()
	var arrays: Array = crown.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i].y += 5.5 if pine else 4.6
	arrays[Mesh.ARRAY_VERTEX] = points
	shifted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	shifted.surface_set_material(0, _material("pine" if pine else "leaves"))
	return shifted


func _material(kind: String) -> StandardMaterial3D:
	if not _materials.has(kind):
		var material := StandardMaterial3D.new()
		material.roughness = 0.95
		match kind:
			"ground":
				# The region colours, toned down for daylight and broken up by a soft noise so
				# the ground is not a flat sheet of colour.
				material.vertex_color_use_as_albedo = true
				material.vertex_color_is_srgb = true
				material.albedo_color = Color(0.62, 0.62, 0.6)
				var grain := FastNoiseLite.new()
				grain.frequency = 0.035
				grain.fractal_octaves = 3
				var ramp := Gradient.new()
				ramp.set_color(0, Color(0.72, 0.72, 0.72))
				ramp.set_color(1, Color(1.0, 1.0, 1.0))
				var texture := NoiseTexture2D.new()
				texture.width = 256
				texture.height = 256
				texture.seamless = true
				texture.noise = grain
				texture.color_ramp = ramp
				material.albedo_texture = texture
				material.uv1_triplanar = true
				material.uv1_scale = Vector3.ONE * 0.06
			"trunk":
				material.albedo_color = Color("5a4030")
			"pine":
				material.albedo_color = Color("2f4a2a")
			"leaves":
				material.albedo_color = Color("4d6b2e")
		_materials[kind] = material
	return _materials[kind]


## Removes the island maps and the label, and gives back the old walkable area.
func clear() -> void:
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
	_root = null
	loaded.clear()
	if _old_bounds != null and _app != null and is_instance_valid(_app.player):
		_app.player.bounds = _old_bounds
	_old_bounds = null
	if _label != null and is_instance_valid(_label):
		_label.queue_free()
	_label = null


# --- where you are ----------------------------------------------------------------

## "Hardwood Desert" and its danger, from a local position. Safe ends at the city walls.
static func place_of(where: Vector3) -> Dictionary:
	var map := Land.map_at(where.x, where.z)
	var tier := Land.ring_of(map)
	# Only inside the city walls is safe; the rest of the city's map is its outskirts.
	if tier == 0 and maxf(absf(where.x), absf(where.z)) > WorldConfig.SAFE_CITY_HALF_M:
		tier = 1
	return {"map": map, "region": Land.pretty(Land.region_of(map)), "tier": tier, "danger": TIERS[tier]}


func _show_place(where: Vector3) -> void:
	var hud: Control = _app.game_screens.game_hud if is_instance_valid(_app.game_screens.game_hud) else null
	if hud == null:
		return
	if _label == null or not is_instance_valid(_label) or _label.get_parent() != hud:
		_label = Label.new()
		_label.name = "PlaceLabel"
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label.add_theme_font_size_override("font_size", 15)
		if _app.get("game_style") != null:
			_app.game_style.label(_label, "text", 4)
		hud.add_child(_label)
	var place := place_of(where)
	_label.text = "%s\n%s" % [place["region"].to_upper(), place["danger"] + ("" if place["tier"] == 0 else "  •  danger %d" % place["tier"])]
	var colors := [Color("8fd16a"), Color("e9dcc4"), Color("d6913f"), Color("e0574c")]
	_label.add_theme_color_override("font_color", colors[place["tier"]])
	var view: Vector2 = hud.get_viewport_rect().size
	var s := HudLayout.scale_for(view)
	_label.size = Vector2(260, 44) * s
	_label.position = Vector2(view.x - HudLayout.EDGE - 170.0 * s - _label.size.x, HudLayout.EDGE + 4.0)
