extends SceneTree
const Body = preload("res://modules/actor-motion/ScrapRaider.glb")
const Injury = preload("res://modules/actor-motion/trauma.gd")
var failures := 0

func check(ok: bool, label: String):
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func _initialize(): call_deferred("run")

func run():
	var model := Body.instantiate()
	root.add_child(model)
	var layer := Injury.new()
	layer.install(model,0)
	var twin := Body.instantiate()
	root.add_child(twin)
	var other := Injury.new()
	other.install(twin,4)
	twin.hide()
	check(other.body.mesh==layer.body.mesh,"shared mesh")
	check(other.body.get_active_material(0)==layer.body.get_active_material(0),"shared material")
	check(absf(layer.body.get_aabb().size.y-1.8)<.001,"metric cap")
	check(layer.body.get_blend_shape_count()==4,"morph count")
	layer.set_layers(Vector4(-1,.5,2,.3),Vector4.ONE,Vector4.ONE)
	check(layer.body.get_blend_shape_value(0)==0 and layer.body.get_blend_shape_value(2)==1,"clamp")
	check(other.body.get_blend_shape_value(2)<.5,"independent shapes")
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-32,25,0)
	root.add_child(sun)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position=Vector3(1.32,1.18,3.3)
	cam.look_at(Vector3(0,.925,0))
	cam.fov=36
	for j in 12:
		var v := Vector4.ZERO
		v[j/3] = 1+j%3
		layer.set_cuts(v)
		layer.moving(true)
		for k in 6: await process_frame
		var joint: BoneAttachment3D = layer.attachments[j/3]
		check(joint.visible and joint.bone_idx>=0,"attachment "+str(j))
		var cap: MeshInstance3D = joint.get_child(0)
		check(cap.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()<1500,"under 500 triangles")
		check(layer.body.get_instance_shader_parameter("cuts")==v,"cut mask")
		check(other.body.get_instance_shader_parameter("cuts")==Vector4.ZERO,"independent cuts")
		if j>=6:
			check(layer.tree.get("parameters/playback").get_current_node()==layer.state,"state "+str(j))
		if OS.get_cmdline_user_args().size()>0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(OS.get_cmdline_user_args()[0]+"/pose%d.jpg"%j,.92)
	layer.set_cuts(Vector4(0,0,3,3))
	check(layer.state=="Crawl","both legs")
	layer.set_cuts(Vector4.ZERO)
	layer.moving(false)
	for socket in layer.attachments.values(): check(not socket.visible,"reset caps")
	check(not layer.tree.active,"release motion")
	twin.free()
	model.free()
	print("Trauma failures: ",failures)
	quit(int(failures>0))
