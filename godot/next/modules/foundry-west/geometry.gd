extends RefCounted
## Group scenery by district and primitive so distant districts can be culled.
const FIELDS := [-680, -565, -420, -305]
## Scenery districts further than this (metres to their middle) are not drawn; the fog hides the edge.
const DISTRICT_RANGE_M := 220.0
## Parts smaller than this on every side (posts, rails, planks) cast no shadow.
const SHADOWLESS_M := 0.6
enum Surface { PLASTER, PAVING, GRASS, WOOD, DIRT, CROWN, BLADE, CROP, TILE, BARK, MASONRY, SPRAY, BRICK, BOARD, IRON, GLASS, STAVE, SIDING }

var root: Node3D
var batches := {}
var shapes := {}
var footprints := []
var distant_crops := {}
var plants := ShaderMaterial.new()
var wheat := ShaderMaterial.new()
var turf := ShaderMaterial.new()
var material := ShaderMaterial.new()

func _init(parent: Node3D):
	root = parent
	material.shader = preload("res://modules/foundry-west/surface.gdshader")
	material.set_shader_parameter("canopy", preload("res://modules/foundry-west/canopy.png"))
	var noise := FastNoiseLite.new()
	noise.frequency = 0.075
	var texture := noise.get_seamless_image(256, 256)
	texture.generate_mipmaps()
	material.set_shader_parameter("grain", ImageTexture.create_from_image(texture))
	turf.shader = preload("res://modules/foundry-west/grass/turf.gdshader")
	turf.set_shader_parameter("fields", Vector4(FIELDS[0],FIELDS[1],FIELDS[2],FIELDS[3]))
	turf.set_shader_parameter("variation", material.get_shader_parameter("grain"))
	# Hand-painted lawn (FreeStylized grass_07, with grass_02 patches; see textures/).
	turf.set_shader_parameter("albedo_tile", preload("res://modules/foundry-west/textures/meadow_albedo.png"))
	turf.set_shader_parameter("normal_tile", preload("res://modules/foundry-west/textures/meadow_normal.png"))
	turf.set_shader_parameter("roughness_tile", preload("res://modules/foundry-west/textures/meadow_roughness.png"))
	turf.set_shader_parameter("albedo_patch", preload("res://modules/foundry-west/textures/meadow_patch_albedo.png"))
	turf.set_shader_parameter("use_patch", true)
	turf.set_shader_parameter("tile_m", TURF_TILE_M)
	turf.set_shader_parameter("tile_gain", TURF_GAIN)
	# One painted bark per tree family (oak, maple, birch, conifer, the fifth).
	for family in BARK_FAMILIES:
		material.set_shader_parameter("bark%d" % family, load("res://modules/foundry-west/textures/bark%d_albedo.png" % family))
		material.set_shader_parameter("bark%d_relief" % family, load("res://modules/foundry-west/textures/bark%d_height.png" % family))
	material.set_shader_parameter("use_bark_tiles", true)
	plants.shader = preload("res://modules/foundry-west/crops.gdshader")
	plants.set_shader_parameter("grain",material.get_shader_parameter("grain"))
	for crop in preload("res://modules/foundry-west/crops.gd").PLANTS:
		var generator = preload("res://modules/foundry-west/crops.gd")
		shapes[crop] = generator.build(crop)
		distant_crops[crop] = generator.build(crop,true)
	wheat.shader = preload("res://modules/foundry-west/wheat.gdshader")
	wheat.set_shader_parameter("heads", preload("res://modules/foundry-west/wheat.png"))
	var drum := CylinderMesh.new()
	drum.radial_segments = 10
	drum.rings = 1
	drum.height = 1.0
	var pine := CylinderMesh.new()
	pine.radial_segments = 8
	pine.top_radius = 0
	pine.height = 1
	shapes.merge({"box": BoxMesh.new(), "gable": PrismMesh.new(), "pine": pine})
	shapes["round"] = drum
	shapes.gable.size = Vector3.ONE
	var leaves := SphereMesh.new()
	leaves.radial_segments = 9
	leaves.rings = 5
	leaves.height = 1
	shapes["leaves"] = leaves
	shapes["trunk"] = _trunk()
	shapes["bough"] = _bough()
	var limb := CylinderMesh.new()
	limb.height = 1.0
	limb.radial_segments = 7
	limb.bottom_radius = 0.5
	limb.top_radius = 0.16
	shapes["limb"] = limb
	shapes["willow"] = preload("res://modules/foundry-west/foliage.gd").willow()
	for species in LEAF_FAMILY.size():
		shapes["spray%d" % species] = preload("res://modules/foundry-west/foliage.gd").build(species)

# Scalloped, drooping branch tips around a raised centre.
func _bough() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 18:
		var a := TAU * i / 18.0
		var b := TAU * (i + 1) / 18.0
		var first := Vector3(cos(a), 0, sin(a))
		var second := Vector3(cos(b), 0, sin(b))
		var point := first * (0.52 if i % 2 else 0.30) + Vector3.DOWN * (0.50 if i % 2 else 0.22)
		var next := second * (0.30 if i % 2 else 0.52) + Vector3.DOWN * (0.22 if i % 2 else 0.50)
		mesh.set_normal((first + Vector3.UP * 0.65).normalized())
		mesh.add_vertex(point)
		mesh.set_normal((second + Vector3.UP * 0.65).normalized())
		mesh.add_vertex(next)
		mesh.set_normal(Vector3.UP)
		mesh.add_vertex(Vector3.UP * 0.5)
		mesh.set_normal(Vector3.DOWN)
		mesh.add_vertex(next)
		mesh.add_vertex(point)
		mesh.add_vertex(Vector3.DOWN * 0.32)
	return mesh.commit()

# Uneven buttresses at the foot converge into a gently leaning shaft.
func _trunk() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var levels := [0.0, 0.10, 0.18, 0.43, 0.77, 1.0]
	var radii := [0.97, 0.61, 0.5, 0.44, 0.37, 0.29]
	const SIDES := 20
	for j in levels.size():
		var t: float = levels[j]
		for i in SIDES + 1:
			var angle := TAU * float(i % SIDES) / SIDES
			var ripple := cos(5.0 * angle + t * 2.1) * exp(-t * 14.0)
			var r: float = radii[j] + ripple * 0.32 + sin(3.0 * angle + t * 5.0) * 0.027
			var axis := Vector3(cos(angle), 0.0, sin(angle))
			mesh.set_normal((axis + Vector3.UP * maxf(0, 1.0 - t * 5.0)).normalized())
			mesh.set_uv(Vector2(float(i) / SIDES, t))
			mesh.add_vertex(axis * r + Vector3(0.12 * sin(t * 4.0), t - 0.5, 0.09 * t))
			if i > 0 and j > 0:
				var k := j * (SIDES + 1) + i
				for idx in [k-1, k, k-SIDES-1, k-1, k-SIDES-1, k-SIDES-2]:
					mesh.add_index(idx)
	return mesh.commit()

# Index the shared detail masks separately from the 15 species meshes.
## The painted lawn repeats every this many metres, at this brightness (low, high) by patch.
const TURF_TILE_M := 3.0
const TURF_GAIN := Vector2(0.86, 1.04)
const BARK_FAMILIES := 5
const LEAF_FAMILY := [0,1,2,3,4, 2,2,0,1,0, 2,4,3,3,4]

static func tree_species(code: int) -> int:
	return 5 * floori((code-1)/50.0) + floori(float((code-1)%25)/5.0)

func part(pos: Vector3, size: Vector3, color: Color, kind := "box", surface := Surface.PLASTER, rotation := Basis.IDENTITY, code := 0, section := 0, cultivar := 0):
	var cell := 14 if surface == Surface.SPRAY else (24 if surface == Surface.CROP else 100)
	if surface == Surface.CROWN:
		var species := tree_species(code)
		part(pos, size, color, "spray%d" % species, Surface.SPRAY, rotation, code)
	if code > 0 and surface in [Surface.BARK, Surface.CROWN, Surface.SPRAY]:
		# The shader accepts five families with ten bark/leaf variations.
		var family: int = LEAF_FAMILY[tree_species(code)]
		code = 1 + family*5 + (code-1)%5 + (25 if (code-1)%50 >= 25 else 0)
	# w: 1 for grass, plus 2 for small parts that need no shadow.
	var small := 2 if maxf(size.x, maxf(size.y, size.z)) < SHADOWLESS_M and surface not in [Surface.CROP, Surface.SPRAY] else 0
	var key := Vector4i(floori(pos.x / cell), floori(pos.z / cell), shapes.keys().find(kind), int(surface == Surface.GRASS) + small)
	if color == Color("737580"):
		surface = Surface.MASONRY
	if color == Color("4c3530"):
		surface = Surface.WOOD
	if kind == "gable":
		surface = Surface.TILE
	if not batches.has(key):
		batches[key] = []
	var basis := rotation * Basis.from_scale(size)
	batches[key].append([Transform3D(basis, pos), color, surface, code, section, cultivar])

func solid(pos: Vector3, size: Vector3, color: Color, surface := Surface.PLASTER, code := 0):
	var kind := "trunk" if surface == Surface.BARK else "box"
	part(pos, size, color, "round" if surface == Surface.STAVE else kind, surface, Basis.IDENTITY, code)
	var body := StaticBody3D.new()
	body.collision_layer = WorldConfig.PHYSICS_LAYER_WORLD
	var collision := CollisionShape3D.new()
	var shape: Shape3D
	if surface in [Surface.BARK, Surface.STAVE]:
		shape = CylinderShape3D.new()
		shape.radius = size.x * 0.5
		shape.height = size.y
	else:
		shape = BoxShape3D.new()
		shape.size = size
	collision.shape = shape
	body.add_child(collision)
	if code > 0 and surface == Surface.BARK:
		body.set_meta("tree_form", code)
	body.position = pos
	root.add_child(body)

## An unseen wall: collision only, for barriers drawn from many small parts.
func blocker(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = WorldConfig.PHYSICS_LAYER_WORLD
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	body.position = pos
	root.add_child(body)


func sign_at(pos: Vector3, title: String, south := true):
	var label := Label3D.new()
	label.position = pos
	label.text = title
	label.font_size = 48
	label.pixel_size = 0.007
	label.modulate = Color("ffdda1")
	label.visibility_range_end = 42
	if not south:
		label.rotate_y(PI)
	root.add_child(label)

func finish():
	var clock := preload("res://modules/foundry-west/growth.gd").new()
	clock.name = "CropGrowth"
	clock.materials.assign([plants, wheat])
	root.add_child(clock)
	for key in batches:
		var instances: Array = batches[key]
		var mesh := MultiMesh.new()
		mesh.mesh = shapes.values()[key.z]
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.use_colors = true
		mesh.use_custom_data = true
		mesh.instance_count = instances.size()
		for i in instances.size():
			mesh.set_instance_transform(i, instances[i][0])
			mesh.set_instance_color(i, instances[i][1].srgb_to_linear())
			mesh.set_instance_custom_data(i, Color(instances[i][2], instances[i][3], instances[i][4],instances[i][5]))
		var group := MultiMeshInstance3D.new()
		group.multimesh = mesh
		group.material_override = turf if key.w & 1 else material
		group.extra_cull_margin = 0.4
		group.visibility_range_end = DISTRICT_RANGE_M
		if key.w & 2:
			group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if instances[0][2] == Surface.CROP:
			var crop: String = shapes.keys()[key.z]
			group.set_meta("crop",crop)
			group.extra_cull_margin = 0.85
			group.material_override = wheat if crop == "wheat" else plants
			group.visibility_range_end = 135
			group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
			if distant_crops.has(crop):
				var distant := MultiMeshInstance3D.new()
				var far_mesh := MultiMesh.new()
				far_mesh.mesh = distant_crops[crop]
				far_mesh.transform_format = MultiMesh.TRANSFORM_3D
				far_mesh.use_custom_data = true
				far_mesh.instance_count = instances.size()
				for i in instances.size():
					far_mesh.set_instance_transform(i, instances[i][0])
					far_mesh.set_instance_custom_data(i, Color(instances[i][2], instances[i][3], instances[i][4],instances[i][5]))
				distant.multimesh = far_mesh
				distant.extra_cull_margin = group.extra_cull_margin
				distant.material_override = plants
				distant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				distant.visibility_range_begin = 39
				distant.visibility_range_end = 135
				group.visibility_range_end = distant.visibility_range_begin
				root.add_child(distant)
		if instances[0][2] == Surface.SPRAY:
			group.visibility_range_end = 65 if mesh.mesh == shapes.willow else 34
			group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		root.add_child(group)
