extends SceneTree
const Manager = preload("res://scripts/module_manager.gd")
const Events = preload("res://scripts/event_bus.gd")
const Pack = preload("res://modules/beast-kings/provider.gd")
var failures := 0

func check(ok: bool, what: String):
	if not ok:
		printerr("FAIL: ",what)
		failures += 1

func _initialize():
	var manager := Manager.new(Events.new())
	check(manager.discover_manifest("res://modules/beast-kings/manifest.json"),"discover")
	check(manager.enable("beast-kings"),"enable")
	var pack = manager.modules["beast-kings"].provider
	check(pack.create_model("../other")==null,"deny foreign paths")
	check(Pack.MODELS.size()==6,"five Kings plus reared pose")
	for key in Pack.MODELS:
		var model: Node3D = pack.create_model(key)
		check(model!=null,key)
		if not model: continue
		var part: MeshInstance3D = model.find_children("*","MeshInstance3D",true,false)[0]
		var bounds := part.mesh.get_aabb()
		var size := bounds.size
		var triangles := 0
		check(absf(bounds.position.y)<0.01,key+" floor")
		for surface in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(surface)
			triangles += arrays[Mesh.ARRAY_INDEX].size()/3
			check(arrays[Mesh.ARRAY_COLOR].size()==arrays[Mesh.ARRAY_VERTEX].size(),key+" colors")
			check(part.get_active_material(surface).vertex_color_use_as_albedo,key+" paint")
			for normal in arrays[Mesh.ARRAY_NORMAL]:
				if not normal.is_finite() or normal.length()<0.95:
					check(false,key+" normals")
					break
		check(triangles>0 and triangles<=20000 and part.mesh.get_surface_count()==2,key+" budget")
		match key:
			"great_bear": check(is_equal_approx(size.y,30.0),key)
			"great_bear_reared": check(is_equal_approx(size.y,55.0),key)
			"dire_wolf": check(is_equal_approx(size.x,50.0),key)
			"elder_komodo": check(is_equal_approx(size.y,16.0) and is_equal_approx(size.x,65.0),key)
			"roc": check(is_equal_approx(size.y,40.0) and is_equal_approx(size.z,120.0),key)
			"world_serpent": check(size.z<70.0 and size.z>50.0,"coiled pose")
		print(key," ",size," ",triangles," triangles")
		model.free()
	check(manager.disable("beast-kings"),"disable")
	check(pack.create_model("roc")==null,"disabled provider")
	check(manager.enable("beast-kings"),"re-enable")
	check(manager.modules["beast-kings"].provider.enabled,"enabled provider")
	manager.disable("beast-kings")
	print("Beast King failures: ",failures)
	quit(int(failures>0))
