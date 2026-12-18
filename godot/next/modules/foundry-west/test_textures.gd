extends SceneTree
## Run in separate processes to detect unwanted full-resolution dependencies.
const Finish = preload("res://scripts/texture_detail.gd")
const Geometry = preload("res://modules/foundry-west/geometry.gd")
var failures := 0

func check(ok: bool, message: String):
	if not ok:
		printerr("FAIL: ",message)
		failures+=1

func _initialize():
	var selected := Finish.profile()
	for model in ["iPhone10,1","iPhone10,4","unknown"]:
		check(Finish.select_profile(model,true,"")=="economy",model)
	for model in ["SM-G973U","SM-G973F"]:
		check(Finish.select_profile(model,true,"")=="balanced",model)
	check(Finish.select_profile("SM-S916B",true,"")=="high","Galaxy S23+")
	check(Finish.select_profile("PC",false,"")=="high","desktop")
	check(Finish.select_profile("PC",false,"economy")=="economy","override")
	var fallback := "res://modules/foundry-west/canopy.png"
	check(Finish.choose(fallback,"ground","economy")==fallback,"missing variant fallback")
	var owner := Node3D.new()
	var world := Geometry.new(owner)
	var grain := Geometry.GRAIN
	check(grain.get_size()==Vector2(256,256),"grain dimensions")
	check(world.material.get_shader_parameter("grain")==grain,"scenery grain")
	check(world.plants.get_shader_parameter("grain")==grain,"crop grain")
	check(world.turf.get_shader_parameter("variation")==grain,"terrain grain")
	var pack = preload("res://modules/foundry-west/provider.gd").new()
	var infected = pack.monster_appearance("infected_TimberWolf",1,1)
	check(infected.material.get_shader_parameter("grain")==grain,"shared infected grain")
	infected.free()
	for channel in ["normal","albedo","roughness"]:
		var path: String = "res://modules/foundry-west/grass/1024_"+channel+".png"
		var tex: Texture2D = world.turf.get_shader_parameter(channel+"_tile")
		var edge := 512 if selected=="economy" else 1024
		check(tex.get_width()==edge and tex.get_height()==edge,channel)
		if edge==512: check(not ResourceLoader.has_cached(path),"grass master loaded")
	var scene := "res://modules/foundry-west/BayHorse.glb"
	for dep in ResourceLoader.get_dependencies(scene):
		check(not dep.ends_with(".png"),"horse master reference")
	var horse = load(scene).instantiate()
	var mesh: Mesh = horse.find_children("*","MeshInstance3D",true,false)[0].mesh
	var hide := mesh.surface_get_material(0) as StandardMaterial3D
	var size := 2048 if selected=="high" else 1024
	for tex in [hide.albedo_texture,hide.normal_texture,hide.roughness_texture]:
		check(tex.get_size()==Vector2(size,size),"horse "+tex.resource_path)
		if size==1024: check(not ResourceLoader.has_cached(tex.resource_path.replace("maps_1024/","")),"horse master loaded")
	check(hide.ao_texture==hide.roughness_texture and hide.metallic_texture==hide.roughness_texture,"packed ORM shared")
	horse.free()
	owner.free()
	print("Foundry textures ",selected," failures ",failures)
	quit(failures)
