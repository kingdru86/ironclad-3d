extends SceneTree
## Desktop audit only. Requires both optional art packs and a real renderer.
## Reading the images back is deliberately kept out of the game.
const Finish = preload("res://scripts/texture_detail.gd")
const Geometry = preload("res://modules/foundry-west/geometry.gd")
var total := 0
var failures := 0

func measure(tex: Texture2D):
	if not tex:
		printerr("Missing texture")
		failures += 1
		return
	var image := tex.get_image()
	if not image or not image.has_mipmaps():
		printerr("Missing mip chain for ",tex.resource_path)
		failures += 1
		return
	print(tex.resource_path," ",image.get_size()," ",image.get_data_size())
	total += image.get_data_size()

func _initialize():
	call_deferred("run")

func run():
	var owner := Node3D.new()
	var world := Geometry.new(owner)
	for layer in ["albedo_tile","normal_tile","roughness_tile"]:
		measure(world.turf.get_shader_parameter(layer))
	# Track the shared grain separately so the existing 15-map audit is comparable.
	var grain: Image = world.material.get_shader_parameter("grain").get_image()
	if not grain or grain.get_format()!=Image.FORMAT_L8 or grain.get_mipmap_count()!=8 or grain.get_data_size()!=87381:
		printerr("Expected one 256px linear grain mask with a full mip chain")
		failures += 1
	else:
		print("Shared grain bytes ",grain.get_data_size())
	owner.free()
	# One representative per shared family. Count the packed ORM only once.
	for kind in ["BayHorse","DireWolf","WorldSerpent","Roc"]:
		var path := "res://modules/foundry-west/" if kind=="BayHorse" else "res://modules/beast-kings/"
		var model: Node = load(path+kind+".glb").instantiate()
		var part: MeshInstance3D = model.find_children("*","MeshInstance3D",true,false)[0]
		var mat := part.mesh.surface_get_material(0)
		for slot in ["albedo_texture","normal_texture","roughness_texture"]:
			measure(mat.get(slot))
		model.free()
	print("%s texture payload %.2f MiB, failures %d" % [Finish.profile(),total/1048576.0,failures])
	quit(int(failures>0))
