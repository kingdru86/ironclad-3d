extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var pack=load("res://modules/beast-kings/provider.gd").new()
	pack.module_enable(null)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.far=2000
	var failures=0
	for key in pack.MODELS:
		var actor=pack.create_model(key)
		root.add_child(actor)
		var part=actor.find_children("*","MeshInstance3D",true,false)[0]
		var player=actor.get_node("AnimationPlayer")
		var controller=actor.get_node("Detail")
		controller.set_process(false)
		var box=part.mesh.get_aabb()
		cam.position=box.get_center()+Vector3(0,0,300)
		var span=max(box.size.x,box.size.y)
		player.pause()
		player.seek(0,true)
		await process_frame
		await RenderingServer.frame_post_draw
		var before=part.bake_mesh_from_current_skeleton_pose().surface_get_arrays(0)[0]
		player.seek(1.5,true)
		await process_frame
		await RenderingServer.frame_post_draw
		var after=part.bake_mesh_from_current_skeleton_pose().surface_get_arrays(0)[0]
		var moved=0
		for j in before.size():
			if before[j].distance_to(after[j])>0.001: moved+=1
		if moved==0: failures+=1
		var tiers=[]
		for pixels in [1200,650,345,150,65,1200]:
			cam.size=span*root.get_visible_rect().size.y/pixels
			for frame in 60:
				controller._process(0.2)
				if controller.pending<0: break
				await process_frame
			tiers.append(controller.level)
		print(key," moved ",moved," tiers ",tiers)
		if tiers!=[0,1,2,3,4,0]: failures+=1
		actor.free()
	print("Failures ",failures)
	quit(failures)
