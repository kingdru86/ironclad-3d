extends SceneTree

class Baseline:
	extends "res://scripts/bootstrap.gd"
	func register_manifests():
		super.register_manifests()
		module_manager.disable("foundry-west")

var failures := 0

func _initialize():
	call_deferred("verify")

func check(ok: bool, message: String):
	if not ok:
		failures += 1
		printerr("FAIL: ", message)

func verify():
	check_materials()
	check_catalog()
	check_plant_forms()
	var bare := Baseline.new()
	root.add_child(bare)
	bare.show_game()
	await physics_frame
	await physics_frame
	check(bare.world_builder.environment_provider == null, "disabled world uses fallback")
	check(bare.player.enabled and bare.player.bounds.size == Vector2(30, 30), "baseline still playable")
	bare.queue_free()
	await process_frame
	var app = load("res://scripts/bootstrap.gd").new()
	root.add_child(app)
	app.show_game()
	await physics_frame
	var player: CharacterBody3D = app.player
	check_wildlife(app.world_root.get_node("Wildlife"),player)
	check_light(app.world_root.get_node("Daylight"))
	check(app.world_root.get_meta("flora_forms")==600,"ten forms for each of 60 plants")
	var models := {}
	var village_material: ShaderMaterial
	for node in app.world_root.find_children("*", "Node3D", true, false):
		if node.has_meta("village_model"):
			for part in node.find_children("*", "MeshInstance3D", true, false):
				if village_material == null:
					village_material = part.material_override
				check(part.material_override == village_material, "buildings share the village material")
			models[node.get_meta("village_model")] = models.get(node.get_meta("village_model"), 0) + 1
	check(village_material != null and village_material.shader == preload("res://materials/ember_surface.gdshader") and village_material.get_shader_parameter("paint") == preload("res://modules/foundry-west/buildings/village_atlas.png"), "Ember uses the village atlas")
	check(models.size() == 9 and models["house_01"] == 4 and models["windmill_01"] == 2, "every village model is placed (%s)" % models)
	# The device's own detail level (Auto) must not change what these checks expect: with the
	# performance guard off the world is drawn at High, and only these checks change the level.
	check(app.module_manager.disable("performance-guard") and not Engine.has_meta("graphics_detail"), "with the guard off no detail level is set")
	check_grass(app.world_root.get_node("NearGrass"))
	check_growth(app.world_root.get_node("CropGrowth"))
	var forms := {}
	var sprays := {}
	var patches := 0
	var rows := {}
	var totals := {}
	var population := 0
	for node in app.world_root.get_children():
		if node is MultiMeshInstance3D and node.visibility_range_end == 34 and node.material_override is ShaderMaterial and node.material_override.shader == preload("res://modules/foundry-west/surface.gdshader"):
			sprays[node.multimesh.mesh] = true
		if node.has_meta("tree_form"):
			var code: int = node.get_meta("tree_form")
			forms[code] = true
			var species := preload("res://modules/foundry-west/geometry.gd").tree_species(code)
			totals[species] = totals.get(species,0) + 1
			population += 1
			var pos: Vector3 = node.position
			check(absf(pos.x)>5 and absf(pos.z)>5, "road and gate approaches clear")
			if absf(pos.z) < 151 and pos.x < -250:
				check(absf(pos.x+500)>20 and absf(pos.z)<17,"farm plots and mill access clear")
			for lot in app.world_builder.environment_provider.footprints:
				check(not lot.grow(2.0).has_point(Vector2(pos.x,pos.z)), "tree clears building")
		if node.has_meta("crop"):
			var kind: String = node.get_meta("crop")
			rows[kind] = rows.get(kind,0) + node.multimesh.instance_count
		if node is GeometryInstance3D and node.material_override is ShaderMaterial:
			var mat = node.material_override
			if mat.shader == preload("res://modules/foundry-west/wheat.gdshader"):
				check(mat.get_shader_parameter("heads").get_width() == 512, "wheat mask")
			if mat.shader == preload("res://modules/foundry-west/grass/turf.gdshader"):
				patches += 1
				for slot in ["albedo_tile", "normal_tile", "roughness_tile"]:
					var tile = mat.get_shader_parameter(slot)
					check(tile is Texture2D and tile.get_size() == Vector2(1024, 1024), slot)
	check(rows == {"pumpkin":1333,"cantaloupe":682,"watermelon":651,"corn":1333,"soybean":1333,"wheat":1333,"tomato":1333,"cotton":1333,"potato":1333}, "eight plots across nine crops")
	const Crops = preload("res://modules/foundry-west/crops.gd")
	for kind in ["tomato","cotton","potato","cantaloupe","watermelon","pumpkin"]:
		var near_mesh := Crops.build(kind)
		var far_mesh := Crops.build(kind,true)
		check(near_mesh.surface_get_array_len(0) > far_mesh.surface_get_array_len(0), kind+" simplified distance mesh")
		for model in [near_mesh,far_mesh]:
			var tags := {}
			for uv in model.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]:
				tags[int(uv.y)] = true
			check(tags.has(1) and tags.has(Crops.PLANTS[kind]+1),kind+" foliage and identifying detail")
	check(population == 430, "tree population (%d)" % population)
	check(totals.size() == 15 and forms.size() == 150, "15 tree types with ten forms each")
	check(sprays.size() == 15, "one shared foliage mesh per species (%d)" % sprays.size())
	for id in range(1,151):
		check(forms.has(id), "tree species and form %d" % id)
	check(patches > 3, "ground, lawns and hills use grass")
	var survey = app.ui.find_children("*", "", true, false).filter(func(node): return node.get_script() == preload("res://modules/foundry-west/map.gd"))
	check(survey.size() == 1, "map registered once")
	if survey.size() == 1:
		var map = survey[0]
		check(map.disc.size() == 96, "circular survey boundary")
		for vertex in map.disc:
			check(is_equal_approx(vertex.distance_to(map.CENTER), map.RADIUS), "rim is circular")
	check(player.bounds.size == Vector2(998, 498), "two sectors with safety margin")
	check(app.world_builder.environment_provider.footprints.size() == 19, "the village's 14 buildings, well and windmill, and the farms' three")
	check_village(app, player)
	player.use_input_actions = false
	player.sprint_input = true
	player.teleport(Vector3(-48, 0.05, 0))
	player.move_input = Vector2.LEFT
	for tick in 2350:
		await physics_frame
		if tick == 1400:
			check(app.status.text.contains("outskirts"), "the fields west of the village are the outskirts")
	check(player.position.x < -260 and player.is_on_floor(), "continuous traversal across sector seam")
	check(app.status.text.contains("Farmland"), "western region on HUD")
	player.teleport(Vector3(-WorldConfig.SAFE_CITY_HALF_M + 10, 0.05, -17.5))
	for tick in 150:
		await physics_frame
	check(player.position.x > 0.6 - WorldConfig.SAFE_CITY_HALF_M and player.position.x < 1.6 - WorldConfig.SAFE_CITY_HALF_M, "the spiked barricade stops a player (%.2f)" % player.position.x)
	for side in [-1, 1]:
		var origin := Vector3(-510, 65, side * 225)
		var ray := PhysicsRayQueryParameters3D.create(origin, origin + Vector3.DOWN * 70, 1)
		var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
		check(not hit.is_empty() and hit.position.y > 5, "hill supports physics on both banks")
	var space := player.get_world_3d().direct_space_state
	check_stockyard(app,space)
	for offset in [0, 9]:
		var edge := Vector3(-420 + offset, 0.65, -18)
		var fence := space.intersect_ray(PhysicsRayQueryParameters3D.create(edge,edge+Vector3.FORWARD*4,1))
		check(fence.is_empty() == (offset == 0), "field has a clear gate and solid rails")
	for offset in [-0.76, 0.76]:
		var edge := Vector3(-500 + offset, 2.48, -14)
		check(space.intersect_ray(PhysicsRayQueryParameters3D.create(edge,edge+Vector3.FORWARD*6,1)).is_empty(), "porch preserves doorway clearance")
	player.move_input = Vector2.UP
	for x in [-500, -497]:
		player.teleport(Vector3(x, 0.05, -14))
		for tick in 85:
			await physics_frame
		if x == -500:
			check(player.position.z < -20, "capsule enters through door")
		else:
			check(player.position.z > -18, "wall beside door blocks capsule")
	await check_detail(app)
	app.queue_free()
	await process_frame
	print("Foundry West: %d failures" % failures)
	quit(1 if failures else 0)

## The world follows the graphics detail level ("graphics_detail" contract): no grass, wildlife or
## birds at Very low, nearer fade distances, and everything back at High.
func check_detail(app) -> void:
	var world: Node3D = app.world_root
	var grass = world.get_node("NearGrass")
	var mesh: GeometryInstance3D = null
	for node in world.find_children("*", "GeometryInstance3D", true, false):
		if node.visibility_range_end > 0.0 and node.visibility_range_begin == 0.0:
			mesh = node
			break
	var full: float = mesh.visibility_range_end
	Engine.set_meta("graphics_detail", 0)
	get_root().get_tree().call_group("graphics_detail", "set_graphics_detail", 0)
	check(world.get_node("RangeScaler").factor == 0.5, "the scaler follows the level")
	check(grass.radius == 0 and not grass.visible and grass.patches.is_empty(), "Very low draws no grass")
	check(not world.get_node("Wildlife").visible and world.get_node("Wildlife").process_mode == Node.PROCESS_MODE_DISABLED, "Very low has no wildlife")
	check(not world.get_node("SkyBirds").visible and not world.get_node("ResidentBirds").visible, "Very low has no birds")
	check(is_equal_approx(mesh.visibility_range_end, full * 0.5), "Very low draws scenery half as far")
	Engine.set_meta("graphics_detail", 1)
	get_root().get_tree().call_group("graphics_detail", "set_graphics_detail", 1)
	check(grass.radius == 1 and world.get_node("Wildlife").visible and not world.get_node("SkyBirds").visible, "Low keeps near grass and wildlife, not flocks")
	var late := MeshInstance3D.new()
	late.visibility_range_end = 40.0
	world.add_child(late)
	await process_frame
	check(is_equal_approx(late.visibility_range_end, 26.0), "scenery added later fades at the level's distance too")
	late.queue_free()
	var person := Node3D.new()
	person.add_to_group("actor_visuals")
	var body := MeshInstance3D.new()
	body.visibility_range_end = 40.0
	person.add_child(body)
	world.add_child(person)
	await process_frame
	check(body.visibility_range_end == 40.0, "people and monsters keep their own distances")
	person.queue_free()
	Engine.remove_meta("graphics_detail")
	get_root().get_tree().call_group("graphics_detail", "set_graphics_detail", 3)
	check(grass.radius == grass.RADIUS and grass.visible and world.get_node("SkyBirds").visible, "High puts everything back")
	check(is_equal_approx(mesh.visibility_range_end, full), "and the full fade distance, never compounded")

func check_grass(grass):
	var spot := Vector3(-495, 0, -9)
	var key := Vector2i(-124, -3)
	grass.refresh(spot)
	var patch = grass.patches[key]
	check(grass.patches.size() == 49, "bounded patch window")
	check(patch.multimesh.visible_instance_count == 196, "full field coverage")
	check(patch.multimesh.mesh == grass.dense, "both blade layers at close range")
	var sample = grass.origins(key)
	for cell in grass.patches:
		for p in grass.origins(cell):
			check(absf(p.y) >= 5.5, "road clear")
			check(absf(p.x + 500) > 2 or absf(p.y) > 18, "mill path clear")
	grass.refresh(spot + Vector3.RIGHT * 12)
	check(grass.patches[key].multimesh.mesh == grass.tuft, "distant detail reduced")
	grass.refresh(Vector3.ZERO)
	check(not grass.patches.has(key), "old cells removed")
	grass.refresh(spot)
	check(grass.origins(key) == sample, "repeatable growth")

func check_growth(clock):
	const Growth = preload("res://modules/foundry-west/growth.gd")
	for split in [false,true]:
		var sections := {}
		for row in range(-42,43,2):
			var section := Growth.section(row,split)
			check(section in [0,1,2,3], "valid crop section")
			sections[section + (4 if split and row > 0 else 0)] = true
		check(sections.size() == (8 if split else 4), "all stages per crop")
	check(not clock.is_stopped(), "growth timer started")
	for phase in 4:
		var start := phase * Growth.STAGE_SECONDS
		check(Growth.phase_at(start) == phase, "stage boundary")
		check(Growth.phase_at(start+Growth.STAGE_SECONDS-1) == phase, "full stage duration")
		clock.apply_phase(phase)
		for mat in clock.materials:
			check(mat.get_shader_parameter("growth_phase") == float(phase), "crop and wheat phases agree")
	check(Growth.phase_at(4*Growth.STAGE_SECONDS) == 0, "visual cycle restarts")
	var reopened := Growth.new()
	clock.refresh()
	root.add_child(reopened)
	check(clock.phase == reopened.phase, "reloaded clock resumes current phase")
	reopened.free()

func check_plant_forms():
	const G = preload("res://modules/foundry-west/geometry.gd")
	const Detail = preload("res://modules/foundry-west/detailing.gd")
	const Crops = preload("res://modules/foundry-west/crops.gd")
	var scene := Node3D.new()
	var g := G.new(scene)
	g.shapes["wheat"] = Detail.wheat_mesh()
	for x in G.FIELDS:
		for side in [-1,1]:
			Detail.field(g,x,side)
	var combinations := {}
	for key in g.batches:
		var crop: String = g.shapes.keys()[key.z]
		if crop not in Crops.HEIGHTS:
			continue
		for data in g.batches[key]:
			check(data[5] >= 0 and data[5] < 10, "valid plant profile")
			combinations[Vector3i(key.z,data[4],data[5])] = true
	check(combinations.size() == 360, "ten profiles per crop in every growth band")
	for crop in Crops.PLANTS:
		var pivots := {}
		for point in g.shapes[crop].surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]:
			pivots[point] = true
		check(pivots.size() > 1, crop+" independent plant anchors")
		for point in g.distant_crops[crop].surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]:
			if not pivots.has(point):
				check(false, crop+" mismatched distance anchor")
				break
	scene.free()

func check_catalog():
	const G = preload("res://modules/foundry-west/geometry.gd")
	const Housing = preload("res://modules/foundry-west/housing.gd")
	const Birds = preload("res://modules/foundry-west/birds.gd")
	var scene := Node3D.new()
	var g := G.new(scene)
	var signatures := {}
	for kind in 15:
		for form in 15:
			var layout := Housing.plan(kind,form)
			var signature := []
			var left := -INF
			var right := INF
			for room in layout.rooms:
				signature.append([room.wall,room.start,room.end,room.door])
				check(room.door-0.8 > room.start+0.06 and room.door+0.8 < room.end-0.06,"room doorway clears partitions")
				if room.side<0: left=room.wall+0.06
				else: right=room.wall-0.06
			signatures[str(signature)] = true
			check(right-left>=2.8 and left<=-0.8 and right>=0.8,"hall and entrance clear")
			Housing.furnish(g,Vector3.ZERO,1,layout)
			check(scene.get_child_count()>=4*layout.rooms.size(),"partitions and furniture")
			for body in scene.get_children():
				var half: float = body.get_child(0).shape.size.x/2
				check(body.position.x+half<=left+0.001 or body.position.x-half>=right-0.001,"unobstructed hall")
				body.free()
			g.batches.clear()
		for form in 10:
			var bird := Birds.model(kind,form)
			check(bird.mesh!=null and bird.get_child_count()==3,"bird body, wings and feet")
			bird.free()
	check(signatures.size()==225,"distinct room layouts")
	scene.free()

func check_materials():
	const Leaves = preload("res://modules/foundry-west/foliage.gd")
	for species in 16:
		var mesh := Leaves.willow() if species == 15 else Leaves.build(species)
		var uv: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
		check(uv.size()==mesh.surface_get_array_len(0),"leaf detail UV count")
		check(uv.has(Vector2.ZERO) and uv.has(Vector2.DOWN),"leaf midrib from root to tip")
		check(uv.has(Vector2(1,0.48)),"leaf outer edge")
	const Door = preload("res://modules/foundry-west/door.gd")
	var room := Node3D.new()
	var grain := NoiseTexture2D.new()
	var door := Door.new()
	door.install(room,Vector3.ZERO,1,Color.BROWN,grain)
	var boards := 0
	for piece in door.hinge.get_children():
		var mat = piece.material_override
		if mat is ShaderMaterial and mat.shader == preload("res://modules/foundry-west/door.gdshader"):
			boards += 1
			check(mat.get_shader_parameter("grain")==grain,"door reuses world grain")
			check(mat.get_shader_parameter("extent")==Vector2(piece.mesh.size.x,piece.mesh.size.y),"board grain scale")
		else:
			check(mat is ShaderMaterial and mat.shader == preload("res://materials/ember_surface.gdshader"), "door fittings use Ember")
	check(boards==9,"seven boards and two braces")
	room.free()

func check_stockyard(app, space: PhysicsDirectSpaceState3D):
	var yard = app.world_root.get_node("Stockyard")
	var species := {}
	for animal in yard.get_children():
		var kind = animal.get_meta("stock")
		species[kind] = species.get(kind,0)+1
		if kind == "horse":
			var rig: Skeleton3D = animal.find_children("*","Skeleton3D",true,false)[0]
			check(rig.get_bone_count() == 75, "horse joint count")
			check(yard.motion.get_animation_list().size() == 8, "horse clips")
			var seen := {}
			for frame in 2600:
				yard._advance_horse(0.033)
				seen[yard.motion.current_animation] = true
				check(absf(animal.position.x) < 5.5 and absf(animal.position.z) < 3.5, "horse stays clear of rails")
			check(seen.has("Walk") and seen.has("Graze") and seen.has("Paw"), "horse routine")
			continue
		var neck: Node3D = animal.get_child(1)
		var body: MeshInstance3D = animal.get_child(0)
		check_surface(body)
		check_surface(neck.get_child(0))
		var bounds: AABB = animal.transform*body.get_aabb()
		var heights := {"horse":[1.45,1.8],"donkey":[1.1,1.5],"cow":[1.35,1.7],"pig":[0.55,0.86],"goat":[0.75,1.01],"alpaca":[0.9,1.18],"dog":[0.5,0.78],"cat":[0.22,0.34],"rabbit":[0.17,0.31],"sheep":[0.72,0.95]}
		# The tail can stand above the withers. Sample the front shoulder only.
		var shoulder := 0.0
		for v in body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if v.x>0.23 and v.x<0.7: shoulder=maxf(shoulder,v.y*animal.scale.y)
		check(shoulder>=heights[kind][0] and shoulder<=heights[kind][1],"shoulder height "+kind+" "+str(shoulder))
		for pitch in 9:
			for yaw in [-0.16,0.0,0.16]:
				var pose := Transform3D(Basis.from_euler(Vector3(0,yaw,-float(neck.get_meta("bend"))*pitch/8.0)),neck.position)
				var head: AABB = animal.transform*pose*neck.get_child(0).get_aabb()
				var envelope := bounds.merge(head)
				check(envelope.position.x> -7.9 and envelope.end.x<7.9 and envelope.position.z> -5.9 and envelope.end.z<5.9,kind+" clears fence")
	check(species.size()==10,"ten kinds of livestock and farm companions")
	for kind in ["horse","donkey","cow","pig","goat","sheep","alpaca","rabbit","dog","cat"]:
		check(species.get(kind)==1,"missing "+kind)
	check_bird_routes(app.world_root.get_node("ResidentBirds"))
	var gate: Vector3 = yard.position+Vector3(3,1.08,-7)
	check(not space.intersect_ray(PhysicsRayQueryParameters3D.create(gate,gate+Vector3.BACK*2,1)).is_empty(),"solid paddock fence")

## The village: every building clear of the plaza, roads and its neighbours, everything inside
## the barricades, every hub's front clear and its walls solid, the gates open and the walls solid.
func check_village(app, player) -> void:
	const Village = preload("res://modules/foundry-west/village.gd")
	const Buildings = preload("res://modules/foundry-west/buildings.gd")
	check(Village.HALF == WorldConfig.SAFE_CITY_HALF_M, "the barricade is the edge of the safe zone")
	var rooms: Array = Village.footprints()
	for i in rooms.size():
		var room: Rect2 = rooms[i]
		check(Rect2(-Village.HALF + 3, -Village.HALF + 3, Village.HALF * 2 - 6, Village.HALF * 2 - 6).encloses(room), "building %d stands inside the barricades" % i)
		check(not room.intersects(Rect2(-11, -11, 22, 22)), "building %d keeps off the plaza" % i)
		check(not room.intersects(Rect2(-3, -Village.HALF - 4, 6, Village.HALF * 2 + 8)), "building %d keeps off the gate road" % i)
		for j in i:
			check(not room.grow(1.5).intersects(rooms[j]), "buildings %d and %d keep apart" % [i, j])
	var farthest := 0.0
	for a: String in Village.PLAN:
		for b: String in Village.PLAN:
			farthest = maxf(farthest, Village.PLAN[a]["at"].distance_to(Village.PLAN[b]["at"]))
	check(farthest / 6.0 < 15.0, "any two hubs are under 15 seconds apart at a run (%.0f m)" % farthest)
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	for id: String in Village.PLAN:
		var at: Vector3 = Village.PLAN[id]["at"]
		var front := Vector3.BACK.rotated(Vector3.UP, Buildings.FACING[Village.PLAN[id]["facing"]])
		var door: Vector3 = at + Vector3.UP * 1.3 + front * (Buildings.SIZES[Village.PLAN[id]["model"]].y / 2)
		check(space.intersect_ray(PhysicsRayQueryParameters3D.create(door + front * 4, door + front * 0.2, 1)).is_empty(), id + " can be walked up to from the street")
		check(not space.intersect_ray(PhysicsRayQueryParameters3D.create(door - front * 20, at + Vector3.UP * 1.3, 1)).is_empty(), id + " has solid walls")
	for z: float in [-Village.HALF, Village.HALF]:
		var through := Vector3(0, 1.0, z)
		check(space.intersect_ray(PhysicsRayQueryParameters3D.create(through + Vector3.BACK * 3, through - Vector3.BACK * 3, 1)).is_empty(), "the gate at z %d is open" % z)
		var beside := Vector3(12, 1.0, z)
		check(not space.intersect_ray(PhysicsRayQueryParameters3D.create(beside + Vector3.BACK * 3, beside - Vector3.BACK * 3, 1)).is_empty(), "the barricade beside the gate at z %d is solid" % z)


func check_bird_routes(residents):
	const Land = preload("res://modules/foundry-west/landscape.gd")
	var ground := Land.new()
	check(residents.get_child_count()==15,"fifteen resident species")
	for id in residents.get_child_count():
		var bird = residents.get_child(id)
		check_surface(bird)
		check_surface(bird.get_child(0))
		check_surface(bird.get_child(1))
		var previous := Vector3.ZERO
		var seen := {}
		for tick in 561:
			residents.animate(bird,id,tick/10.0)
			var state: String = bird.get_meta("behavior")
			var p: Vector3 = bird.position
			seen[state]=true
			check(p.is_finite() and (tick==0 or previous.distance_to(p)<1.1),"continuous "+bird.name)
			previous=p
			if state=="swimming":
				check(absf(p.y-Land.LEVEL)<0.09 and ground._ground_y(p.x,p.z)<Land.LEVEL,"swimming above pond bed")
				check(not bird.get_child(2).visible,"feet tucked while swimming")
			if state=="wading":
				check(ground._ground_y(p.x,p.z)<Land.LEVEL and p.y>Land.LEVEL,"wading at pond edge")
			if state=="perching":
				check(is_equal_approx(p.y-0.22*bird.get_meta("length"),1.36),"feet at post height")
			if state=="flight":
				check(not bird.get_child(2).visible and bird.get_child(0).scale.x>0.99,"flight pose")
		var rest := "foraging"
		if id in [5,8,9]: rest="swimming"
		elif id==10: rest="wading"
		elif id in [0,1,2,3,6,7]: rest="perching"
		check(seen.has_all([rest,"takeoff","flight","landing"]),bird.name+" cycle")
	ground.grass.free()

func check_surface(part: MeshInstance3D):
	var arrays := part.mesh.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	check(indices.size()>vertices.size(),"shared animal vertices")
	check(part.material_override.get_shader_parameter("grain") is Texture2D,"animal detail sampler")
	for i in vertices.size():
		if not vertices[i].is_finite() or not normals[i].is_normalized():
			check(false,"invalid animal vertex or normal in "+part.get_parent().name)
			break

func check_light(clock):
	var light: DirectionalLight3D = clock.sun
	var start: float = clock.hour
	check(light.shadow_enabled,"sun casts shadows")
	clock.set_hour(8.0)
	var am := light.global_basis.z
	clock.set_hour(12.0)
	check(light.global_basis.z.y>am.y,"shorter shadows at noon")
	var noon: float = light.light_energy
	clock.set_hour(16.0)
	check(light.global_basis.z.x*am.x<0.0,"shadow direction reverses")
	clock.set_hour(21.0)
	check(light.light_energy>0 and light.light_energy<noon,"weaker moonlight")
	check(clock.sky_env.sky.sky_material.get_shader_parameter("daylight")==0.0,"night sky")
	clock.set_hour(23.99)
	clock._process(1.2)
	check(is_equal_approx(clock.hour,0.01),"visual day wraps")
	clock.set_hour(start)

func check_wildlife(pack, player):
	const Beast = preload("res://modules/foundry-west/beast.gd")
	check(pack.player==player and pack.get_child_count()==4,"wildlife bound on world entry")
	for animal in pack.get_children():
		var defensive: bool = animal.name in ["BrownBear","WildBoar"]
		var approach: Vector2 = animal.home + Vector2.DOWN*(7 if defensive else 15)
		animal.advance(0.05,approach)
		if defensive:
			check(animal.state==Beast.State.WARN,"defensive warning")
			for i in 30:
				animal.advance(0.05,approach)
			check(animal.point==animal.home,"no charge at warning distance")
			animal.advance(0.05,animal.home+Vector2.DOWN*12)
			check(animal.state==Beast.State.RETURN,"withdrawal ends warning")
			approach = animal.home+Vector2.DOWN*3
			for i in 28:
				animal.advance(0.05,approach)
		check(animal.state==Beast.State.HUNT,"pursuit for "+animal.name)
		check(animal.paws.size()==4 and animal.shins.size()==4,"four articulated limbs")
		var lifted := false
		var open_jaw := false
		var struck := false
		var recovered := false
		for i in 88:
			animal.advance(0.05,approach)
			for paw in animal.paws:
				var height: float = (paw.global_position.y-animal.global_position.y)/animal.rig.scale.x
				check(height>=0.04 and height<0.38,"paw clearance "+animal.name)
				lifted = lifted or (animal.state==Beast.State.HUNT and height>0.14)
			open_jaw = open_jaw or (animal.state==Beast.State.STRIKE and animal.jaw.rotation.z < -0.36)
			struck = struck or animal.state==Beast.State.STRIKE
			recovered = recovered or animal.state==Beast.State.RECOVER
		check(lifted and open_jaw,"stride and jaw motion "+animal.name)
		check(struck and recovered,"lunge and cooldown for "+animal.name)
		for i in 160:
			animal.advance(0.05,Vector2.ZERO)
		check(animal.state==Beast.State.ROAM and animal.home.distance_to(animal.point)<0.12,"leash resets "+animal.name)
