extends SceneTree
const Policy = preload("res://scripts/mesh_detail.gd")
const Factory = preload("res://modules/foundry-west/provider.gd")
var failures := 0

func _initialize():
	call_deferred("run")

func check(ok: bool, label: String):
	if not ok:
		failures+=1
		printerr("FAIL: ",label)

func run():
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	cam.position = Vector3(0,1,9)
	var box := AABB(Vector3(-1,-1,-1),Vector3(2,2,2))
	cam.fov=80
	var far := Policy.coverage(cam,Transform3D.IDENTITY,box)
	cam.fov=20
	check(Policy.coverage(cam,Transform3D.IDENTITY,box)>far*3,"FOV zoom")
	check(Policy.tier(500,1,0,"small")==1 and Policy.tier(500,0,0,"small")==0,"dead band")
	check(Policy.tier(2000,4,1,"medium")==1,"mobile cap")
	var factory := Factory.new()
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../server/modules/combat/manifest.json")).config.defaults
	var roster := []
	for group in cfg.spawns:
		for code in group.get("variants",{}):
			if code not in ["infected_RustHound","infected_Horse"]:
				roster.append(code.trim_prefix("infected_"))
	for kind in roster:
		var actor = factory.monster_appearance("infected_"+kind,3,2)
		root.add_child(actor)
		var detail = actor.find_child("AnimalDetail",true,false)
		var counts := []
		for tier in 5:
			detail.select(tier)
			detail.finish_build()
			detail.select(tier)
			actor.drive(0.1,1.3)
			var total := 0
			for part in detail.parts:
				var m = part.mesh
				total+=maxi(m.surface_get_array_index_len(0),m.surface_get_array_len(0))/3
			if tier==0:
				var cap := int(Policy.settings.triangles[detail.profile][0])
				check(total<=cap and total>=cap*0.98,kind+" close-up budget")
			counts.append(total)
			if tier>0: check(total<counts[tier-1],kind+" falling triangle count")
		print(kind," ",detail.profile," ",counts)
		detail.select(0)
		check(detail.cache.size()==5 and detail.level==0,kind+" cached return")
		check(actor.look==2 and (not actor.wild or not actor.wild.shins[1].visible),kind+" injury persists")
		actor.free()
	# Move only the camera zoom. The original geometry stays live until the
	# worker is done and the main thread can swap every animated part together.
	var wolf = factory.monster_appearance("infected_TimberWolf",12,1)
	root.add_child(wolf)
	var controller = wolf.find_child("AnimalDetail",true,false)
	controller.set_process(false)
	cam.position = Vector3(0,1,24)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	for expected in [4,2,0,4]:
		var extent: AABB = controller.anchor.global_transform*controller.bounds
		var span := maxf(extent.size.x,extent.size.y)
		cam.size = span*root.get_visible_rect().size.y/[850,360,185,90,23][expected]
		var deadline := Time.get_ticks_msec()+5000
		while controller.level!=expected and Time.get_ticks_msec()<deadline:
			controller._process(0.25)
			await process_frame
		check(controller.level==expected,"automatic zoom tier "+str(expected))
	wolf.free()
	print("Animal detail failures: ",failures)
	quit(int(failures>0))
