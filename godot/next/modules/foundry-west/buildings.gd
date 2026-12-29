extends RefCounted

const Ember = preload("res://materials/ember.gd")
## The village's modelled buildings and its textured streets.
##
## Every model in buildings/ shares village_atlas.png, stands on its floor at the origin and faces
## +Z. `place` puts one down facing a given way and walls it with unseen collision a little inside
## its footprint (the roof overhangs). `street` lays a cobbled or dirt surface that tiles by world
## position, so overlapping streets meet without a seam; `lane` lays the grass-edged path, one tile
## across its width, repeating along its length.

const Geometry = preload("res://modules/foundry-west/geometry.gd")

const FOLDER := "res://modules/foundry-west/buildings/"
## Width (x) and depth (z) of each model's footprint before turning, overhangs included.
const SIZES := {
	"inn_01": Vector2(12, 9), "smithy_01": Vector2(9, 7), "store_01": Vector2(8, 7),
	"shrine_01": Vector2(7, 10), "house_01": Vector2(6, 6), "house_02": Vector2(7, 6),
	"house_03": Vector2(8, 7), "well_01": Vector2(3.54, 2.72), "windmill_01": Vector2(6.6, 7.4),
}
## How far in from the footprint the unseen walls stand, for the eaves.
const EAVES_M := 0.6
const WALL_HEIGHT_M := 4.0
## A lane's width: its texture is about half path and half grass edge, so the path is ~2.3 m.
const LANE_M := 5.0
## One cobble or dirt tile covers this many metres.
const TILE_M := 4.0
## The cobbles are drawn bright; toned down they sit with the painted buildings in daylight.
const TINTS := {"road_cobble": Color(0.72, 0.7, 0.66)}
## Turns a model so its front (+Z) faces this way.
const FACING := {"south": 0.0, "east": PI / 2, "north": PI, "west": -PI / 2}

static var _surfaces := {}


## The footprint on x/z of `model` standing at `at` and facing `facing`.
static func footprint(model: String, at: Vector3, facing: String) -> Rect2:
	var size: Vector2 = SIZES[model]
	if facing in ["east", "west"]:
		size = Vector2(size.y, size.x)
	return Rect2(Vector2(at.x, at.z) - size / 2, size)


## Puts `model` at `at` facing `facing`. `open_front` leaves the front without a wall (the
## smithy's forge is walk-up). Returns the model's node.
static func place(g: Geometry, model: String, at: Vector3, facing: String, open_front := false) -> Node3D:
	var node: Node3D = (load(FOLDER + model + ".glb") as PackedScene).instantiate()
	if not _surfaces.has("village_atlas"):
		_surfaces["village_atlas"] = Ember.surface(Color.WHITE, preload("res://modules/foundry-west/buildings/village_atlas.png"))
	for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _surfaces["village_atlas"]
	node.position = at
	node.rotation.y = FACING[facing]
	node.set_meta("village_model", model)
	g.root.add_child(node)
	var rect := footprint(model, at, facing).grow(-EAVES_M)
	g.footprints.append(footprint(model, at, facing))
	if not open_front:
		g.blocker(Vector3(rect.get_center().x, WALL_HEIGHT_M / 2, rect.get_center().y), Vector3(rect.size.x, WALL_HEIGHT_M, rect.size.y))
		return node
	# Back and both sides only, in the model's own frame, turned like the model.
	var size: Vector2 = SIZES[model] - Vector2.ONE * EAVES_M * 2
	var turn := Basis(Vector3.UP, FACING[facing])
	for wall: Array in [[Vector3(0, 0, -size.y / 2), Vector3(size.x, 0, 0.4)], [Vector3(-size.x / 2, 0, 0), Vector3(0.4, 0, size.y)], [Vector3(size.x / 2, 0, 0), Vector3(0.4, 0, size.y)]]:
		var span: Vector3 = (turn * wall[1]).abs()
		g.blocker(at + turn * wall[0] + Vector3.UP * WALL_HEIGHT_M / 2, Vector3(maxf(span.x, 0.4), WALL_HEIGHT_M, maxf(span.z, 0.4)))
	return node


## Sets the windmill model's sails turning round their axle, one turn every `seconds`.
static func turn_sails(mill: Node3D, seconds := 18.0) -> void:
	var sails: Node3D = mill.find_child("Blades", true, false)
	if sails != null:
		var from := sails.rotation.z
		sails.create_tween().set_loops().tween_property(sails, "rotation:z", from + TAU, seconds).from(from)


## A cobbled ("road_cobble") or dirt ("road_dirt") rectangle centred at `centre` (x, z).
static func street(g: Geometry, centre: Vector2, size: Vector2, texture := "road_cobble", lift := 0.0) -> void:
	_strip(g, Vector3(centre.x, 0.012 + lift, centre.y), size, _surface(texture, true), 0.0)


## The grass-edged path from `from` to `to` (x, z), `width` metres across. Runs along x or z.
static func lane(g: Geometry, from: Vector2, to: Vector2, width := LANE_M) -> void:
	var along := to - from
	var length := along.length()
	var strip := _strip(g, Vector3((from.x + to.x) / 2, 0.008, (from.y + to.y) / 2), Vector2(width, length), _surface("path_edge", false), atan2(along.x, along.y))
	strip.material_override = strip.material_override.duplicate()
	(strip.material_override as ShaderMaterial).set_shader_parameter("uv_scale", Vector2(1, length / width))


static func _strip(g: Geometry, at: Vector3, size: Vector2, material: Material, turn: float) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = size
	var strip := MeshInstance3D.new()
	strip.mesh = plane
	strip.material_override = material
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strip.position = at
	strip.rotation.y = turn
	g.root.add_child(strip)
	return strip


## One shared material per texture: world-tiled for streets, tile-across for lanes.
static func _surface(texture: String, world: bool) -> ShaderMaterial:
	if _surfaces.has(texture):
		return _surfaces[texture]
	var mat := Ember.surface(TINTS.get(texture, Color.WHITE), load(FOLDER + texture + ".png"))
	if world:
		mat.set_shader_parameter("world_tile", true)
		mat.set_shader_parameter("uv_scale", Vector2.ONE / TILE_M)
	_surfaces[texture] = mat
	return mat
