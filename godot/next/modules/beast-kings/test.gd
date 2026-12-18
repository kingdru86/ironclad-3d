extends SceneTree
const Finish = preload("res://scripts/texture_detail.gd")
const Manager = preload("res://scripts/module_manager.gd")
const Events = preload("res://scripts/event_bus.gd")
const Pack = preload("res://modules/beast-kings/provider.gd")
var failures := 0

func check(ok: bool, what: String):
	if not ok:
		printerr("FAIL: ",what)
		failures += 1

func _initialize():
	call_deferred("run")

func run():
	var profile := Finish.profile()
	check(Finish.edge_for("pelt_rough.png","king","high",true)==1024,"mobile roughness cap")
	check(Finish.edge_for("scale_normal.png","king","high",true)==2048,"mobile normal detail")
	check(Finish.edge_for("scale_rough.png","king","high",false)==2048,"desktop roughness")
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
		var policy: Dictionary = preload("res://scripts/mesh_detail.gd").settings
		var target_close := int(policy.king_close.get(Pack.MODELS[key],policy.triangles.king[0]))
		check(triangles<=target_close and triangles>=target_close*0.99,key+" close-up budget")
		check(triangles>=150000 and triangles<=200000 and part.mesh.get_surface_count()==3,key+" budget")
		# Long animals are compared by length. All silhouettes fit below
		# the roof and within a 8 m horizontal envelope.
		var measured := {"great_bear":2.86,"great_bear_reared":4.95,"dire_wolf":3.39,
			"elder_komodo":7.8,"roc":6.4,"world_serpent":4.8}
		var axis := 0 if key=="elder_komodo" else (2 if key in ["roc","world_serpent"] else 1)
		check(absf(size[axis]-measured[key])<.01,key+" metric silhouette")
		check(size.y<=4.96 and size[size.max_axis_index()]<8.0 and size[axis]>1.8,key+" house envelope")
		print(key," ",size," ",triangles," triangles")
		root.add_child(model)
		var rig: Skeleton3D = model.get_node("Skeleton3D")
		var detail = model.get_node("Detail")
		detail.set_process(false)
		var expected := int({"roc":44,"elder_komodo":42,"world_serpent":44,"dire_wolf":45}.get(key,40))
		check(rig.get_bone_count()==expected and part.skin.get_bind_count()==expected,key+" rig")
		var player: AnimationPlayer = model.get_node("AnimationPlayer")
		var jaw := rig.find_bone("Jaw0")
		player.advance(0.0)
		var anchor := rig.find_bone("Coil31" if key=="world_serpent" else ("KeelL" if key=="roc" else "RibL"))
		check(anchor>=0,key+" muscle control")
		var relaxed := rig.get_bone_pose_position(anchor)
		var before := rig.get_bone_global_pose(jaw)
		player.advance(1.5)
		check(relaxed.distance_to(rig.get_bone_pose_position(anchor))>0.001,key+" local muscle contraction")
		check(not before.is_equal_approx(rig.get_bone_global_pose(jaw)),key+" jaw motion")
		check(detail.tier_for_pixels(100)==3 and detail.tier_for_pixels(60)==4,key+" far thresholds")
		for tier in [1,2,3,4,0]:
			var until := Time.get_ticks_msec()+10000
			while detail.level!=tier and Time.get_ticks_msec()<until:
				detail.request_tier(tier)
				await process_frame
			check(detail.level==tier,key+" tier "+str(tier))
			# Check the actual gaze and jaw landmarks at every mesh tier.
			if key in ["great_bear","great_bear_reared","dire_wolf","elder_komodo"]:
				var eyes: PackedVector3Array = part.mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
				var gaze := Vector3.ZERO
				var left := false
				var right := false
				for point in eyes:
					gaze += point
					left = left or point.z < 0
					right = right or point.z > 0
				var expected_y := {"great_bear":2.38,"great_bear_reared":4.47,"dire_wolf":2.45,"elder_komodo":1.01}
				check(left and right and absf(gaze.y/eyes.size()-expected_y[key])<.02,key+" eye line "+str(tier))
			if key=="roc":
				# Sample the crown, excluding the swept primary feathers.
				# Fine plumage can stand up to 3 cm above the skull.
				var crown := -INF
				var reach := 0.0
				for point in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					if point.x>.14 and absf(point.z)<.31:
						crown = maxf(crown,point.y)
					reach = maxf(reach,absf(point.z))
				check(absf(crown-2.30)<.03,"Roc foot to crown "+str(tier))
				check(absf(reach-3.20)<.01,"Roc wing reach "+str(tier))
			if key=="elder_komodo":
				# Check the Komodo dragon in profile. Its back rises only
				# slightly towards the skull, with clearance under the belly.
				var belly := INF
				var shoulder := -INF
				var throat := INF
				var chin := INF
				var crown := -INF
				var snout := -INF
				var tip := INF
				var chest_width := 0.0
				var head_width := 0.0
				var tail_height := Vector3.ZERO
				var feet := [INF,INF,INF,INF]
				for point in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					# Hide bounds exclude the free tongue on the enamel surface.
					snout = maxf(snout,point.x)
					tip = minf(tip,point.x)
					if absf(point.x)<.11: chest_width = maxf(chest_width,2*absf(point.z))
					if point.x>2.07 and point.x<2.31: head_width = maxf(head_width,2*absf(point.z))
					# Dorsal heights along the taper, measured from the floor.
					if point.x>-1.65 and point.x< -1.39: tail_height.x = maxf(tail_height.x,point.y)
					if point.x>-3.09 and point.x< -2.82: tail_height.y = maxf(tail_height.y,point.y)
					if point.x>-4.42 and point.x< -4.17: tail_height.z = maxf(tail_height.z,point.y)
					if absf(point.z)<.16:
						if point.x>0 and point.x<.24: belly = minf(belly,point.y)
						if point.x>.95 and point.x<1.12: shoulder = maxf(shoulder,point.y)
						if point.x>1.37 and point.x<1.53: throat = minf(throat,point.y)
						if point.x>1.47: crown = maxf(crown,point.y)
						if point.x>2.36 and point.x<2.51: chin = minf(chin,point.y)
					if absf(point.z)>.62:
						var foot := int(point.x>0)*2+int(point.z>0)
						feet[foot] = minf(feet[foot],point.y)
				var skull := rig.get_bone_global_rest(rig.find_bone("Skull")).origin
				var girdle := rig.get_bone_global_rest(rig.find_bone("Spine3")).origin
				var vent := rig.get_bone_global_rest(rig.find_bone("Tail0")).origin.x
				var svl := snout-vent
				check(absf((snout-skull.x)/svl-.18)<.01,key+" head proportion "+str(tier))
				check(absf((vent-tip)/svl-1.0)<.02,key+" tail proportion "+str(tier))
				check(chest_width>.9 and chest_width<1.01 and absf(head_width/chest_width-.48)<.035,
					key+" cheek to trunk width "+str(tier))
				check(tail_height.x>tail_height.y and tail_height.y>tail_height.z and tail_height.z<.16,
					key+" tail taper "+str(tier))
				check(skull.distance_to(girdle)<1.05,key+" compact neck "+str(tier))
				check(belly>.05 and belly<.15 and throat>.39 and throat<.51,key+" belly and throat "+str(tier))
				check(crown>shoulder and crown-shoulder<.20,key+" low head carriage "+str(tier))
				check(feet.max()<.04,key+" four grounded feet "+str(tier))
				check(absf(chin-.76)<.02,key+" resting lower jaw "+str(tier))
			var count := 0
			var active := {}
			for surface in part.mesh.get_surface_count():
				var arrays := part.mesh.surface_get_arrays(surface)
				count += arrays[Mesh.ARRAY_INDEX].size()/3
				var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
				var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
				check(weights.size()==arrays[Mesh.ARRAY_VERTEX].size()*4,key+" four influences")
				for i in range(0,weights.size(),4):
					if absf(weights[i]+weights[i+1]+weights[i+2]+weights[i+3]-1.0)>0.001:
						check(false,key+" normalized weights")
						break
					for j in range(i,i+4):
						if weights[j]>0.0001: active[joints[j]]=true
			if tier==0: check(active.size()==expected,key+" all joints weighted")
			check(active.has(anchor),key+" skinned muscle driver "+str(tier))
			var skin := part.get_active_material(0) as StandardMaterial3D
			var imported := part.mesh.surface_get_material(0) as StandardMaterial3D
			var family := "scale" if key in ["elder_komodo","world_serpent"] else ("plume" if key=="roc" else "pelt")
			var path := "res://modules/beast-kings/"+family
			var glb := Pack.Detail.path_for(Pack.MODELS[key],tier)
			for dep in ResourceLoader.get_dependencies(glb):
				check(not dep.ends_with(".png"),"no baked texture dependency "+glb)
			for layer in ["tone","normal","rough"]:
				var source: String = path+"_"+layer+".png"
				var slot: String = {"tone":"albedo_texture","normal":"normal_texture","rough":"roughness_texture"}[layer]
				var selected := Finish.choose(source,"king",profile)
				check(skin.get(slot).resource_path==selected,key+" "+layer)
				var edge := 1024 if profile=="economy" or (layer=="rough" and OS.has_feature("mobile")) else 2048
				check(skin.get(slot).get_size()==Vector2(edge,edge),key+" "+profile+" "+layer)
				if edge<2048:
					check(not ResourceLoader.has_cached(source),key+" no master in memory "+layer)
			check(skin.metallic_specular<=0.22 and skin.roughness==1.0,key+" dry hide")
			check(imported.albedo_texture==skin.albedo_texture and imported.normal_texture==skin.normal_texture
				and imported.roughness_texture==skin.roughness_texture and imported.normal_enabled
				and is_equal_approx(imported.normal_scale,skin.normal_scale)
				and is_equal_approx(imported.metallic_specular,skin.metallic_specular),key+" imported and runtime materials")
			check(skin.roughness_texture!=skin.albedo_texture,key+" independent roughness")
			var target := int([triangles,75000,35000,15000,5000][tier])
			check(abs(count-target)<target*.04,key+" triangle budget "+str(tier))
			check(part.get_active_material(0).normal_enabled,key+" relief")
			check(part.mesh.get_surface_count()==3,key+" hide, pigment and enamel")
			check(not part.get_active_material(1).emission_enabled,key+" non-emissive pigment")
			var enamel := part.get_active_material(2) as StandardMaterial3D
			check(enamel != null and enamel.roughness < 0.3 and not enamel.emission_enabled and enamel.vertex_color_use_as_albedo,key+" polished surface")
			check(rig==model.get_node("Skeleton3D"),key+" same skeleton")
		model.get_node("AnimationPlayer").stop()
		model.free()
	check(manager.disable("beast-kings"),"disable")
	check(pack.create_model("roc")==null,"disabled provider")
	check(manager.enable("beast-kings"),"re-enable")
	check(manager.modules["beast-kings"].provider.enabled,"enabled provider")
	manager.disable("beast-kings")
	print("Beast King failures: ",failures)
	quit(int(failures>0))
