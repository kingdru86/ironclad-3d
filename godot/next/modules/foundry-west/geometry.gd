extends RefCounted
## Group scenery by district and primitive so distant districts can be culled.
enum Surface { PLASTER, PAVING, GRASS, WOOD, DIRT, CROWN, BLADE, CROP, TILE }

var root: Node3D
var batches := {}
var shapes := {}
var footprints := []
var turf := ShaderMaterial.new()
var material := ShaderMaterial.new()

func _init(parent: Node3D):
	root = parent
	material.shader = preload("res://modules/foundry-west/surface.gdshader")
	var noise := FastNoiseLite.new()
	noise.frequency = 0.075
	var texture := noise.get_seamless_image(256, 256)
	texture.generate_mipmaps()
	material.set_shader_parameter("grain", ImageTexture.create_from_image(texture))
	turf.shader = preload("res://modules/foundry-west/grass/turf.gdshader")
	turf.set_shader_parameter("variation", material.get_shader_parameter("grain"))
	turf.set_shader_parameter("albedo_tile", preload("res://modules/foundry-west/grass/1024_albedo.png"))
	turf.set_shader_parameter("normal_tile", preload("res://modules/foundry-west/grass/1024_normal.png"))
	turf.set_shader_parameter("roughness_tile", preload("res://modules/foundry-west/grass/1024_roughness.png"))
	var pine := CylinderMesh.new()
	pine.radial_segments = 8
	pine.top_radius = 0
	pine.height = 1
	shapes = {"box": BoxMesh.new(), "gable": PrismMesh.new(), "pine": pine}
	shapes.gable.size = Vector3.ONE
	var leaves := SphereMesh.new()
	leaves.radial_segments = 9
	leaves.rings = 5
	leaves.height = 1
	shapes["leaves"] = leaves
	shapes["tuft"] = _tuft()

func _tuft() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		var side := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var foot := Vector3.DOWN * 0.5 + side * (0.045 * i)
		mesh.set_normal(Vector3.UP)
		mesh.add_vertex(foot - side * 0.045)
		mesh.add_vertex(foot + side * 0.045)
		mesh.add_vertex(foot + Vector3.UP * (0.65 + 0.35 * cos(i)) + side * 0.17)
	return mesh.commit()

func part(pos: Vector3, size: Vector3, color: Color, kind := "box", surface := Surface.PLASTER):
	var cell := 28 if kind == "tuft" else 100
	var key := Vector4i(floori(pos.x / cell), floori(pos.z / cell), shapes.keys().find(kind), int(surface == Surface.GRASS))
	if color == Color("4c3530"):
		surface = Surface.WOOD
	if kind == "gable":
		surface = Surface.TILE
	if not batches.has(key):
		batches[key] = []
	var basis := Basis.from_scale(size)
	batches[key].append([Transform3D(basis, pos), color, surface])

func solid(pos: Vector3, size: Vector3, color: Color, surface := Surface.PLASTER):
	part(pos, size, color, "box", surface)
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
			mesh.set_instance_custom_data(i, Color(instances[i][2], 0, 0))
		var group := MultiMeshInstance3D.new()
		group.multimesh = mesh
		group.material_override = turf if key.w == 1 else material
		group.extra_cull_margin = 0.4
		if mesh.mesh == shapes.tuft:
			group.visibility_range_end = 68
			group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(group)
