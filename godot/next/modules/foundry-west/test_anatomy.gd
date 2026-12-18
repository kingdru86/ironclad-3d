extends SceneTree
## Compatibility renderer. Isolate the vertex deformation by freezing all transforms.
const Beast = preload("res://modules/foundry-west/beast.gd")
const Stock = preload("res://modules/foundry-west/pasture.gd")
const Birds = preload("res://modules/foundry-west/birds.gd")
const Infected = preload("res://modules/foundry-west/infected.gd")
var failures := 0

func _initialize():
	call_deferred("run")

func run():
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	root.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45,35,0)
	root.add_child(sun)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.065
	var tile := noise.get_seamless_image(256,256)
	tile.generate_mipmaps()
	var grain := ImageTexture.create_from_image(tile)
	var flyers := {}
	for i in Birds.TYPES.size():
		flyers[Birds.TYPES[i][0]] = i
	var roster := Beast.Catalog.SPECIES.keys()+Stock.STOCK.keys()+flyers.keys()+["infected"]
	for kind in roster:
		var actor: Node3D
		var mat: ShaderMaterial
		var center := Vector3(0,1,0)
		cam.size = 2.8
		if Beast.Catalog.SPECIES.has(kind):
			var animal := Beast.new()
			animal.setup(kind,Vector2.ZERO,grain)
			animal.pose(0.1,0.3,3.0)
			if animal.legs[0].get_child(0).scale.x<=1.0: failures+=1
			var leg: MeshInstance3D = animal.legs[0].get_child(0)
			var tags: PackedColorArray = leg.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			if absf(tags[0].a-0.5)>0.01:
				printerr("FAIL: missing leg hair direction for ",kind)
				failures+=1
			actor = animal
			mat = animal.thorax.material_override
			center.y = animal.rig.scale.y*0.8
			cam.size = animal.rig.scale.y*2.3
		elif Stock.STOCK.has(kind):
			var yard := Stock.new()
			yard.coat.shader = preload("res://modules/foundry-west/coat.gdshader")
			yard.coat.set_shader_parameter("grain",grain)
			var spec: Array = Stock.STOCK[kind].duplicate()
			spec[0]=0
			spec[1]=0
			spec[2]=0
			center.y *= spec[4]
			cam.size *= spec[4]
			yard._animal(kind,spec)
			actor = yard
			mat = yard.horse_hide if kind=="horse" else yard.hides[0]
			if yard.motion: yard.motion.pause()
		elif flyers.has(kind):
			var bird := Birds.model(flyers[kind],4,true)
			Birds.dress(bird,grain)
			actor = bird
			mat = bird.material_override
			center.y = 0.0
			cam.size = bird.get_meta("length")*1.25
		else:
			var undead := Infected.new("TimberWolf",2,grain,2)
			actor = undead
			mat = undead.wild.thorax.material_override
			center.y = 0.65
			cam.size = 1.9
		actor.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(actor)
		cam.position = center+(Vector3(1.8,1.1,-3) if flyers.has(kind) else Vector3(1.8,1.1,3))
		cam.look_at(center)
		var frames := []
		for state in [-1.0,1.0]:
			mat.set_shader_parameter("effort",Vector3(state,state,-state))
			await process_frame
			await RenderingServer.frame_post_draw
			frames.append(root.get_texture().get_image().get_data())
		if frames[0]==frames[1]:
			printerr("FAIL: no visible contraction for ",kind)
			failures += 1
		actor.free()
	print(roster.size()," anatomy render cases, failures ",failures)
	quit(failures)
