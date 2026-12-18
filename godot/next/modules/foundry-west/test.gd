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
	var patches := 0
	for node in app.world_root.get_children():
		if node is GeometryInstance3D and node.material_override is ShaderMaterial:
			var mat = node.material_override
			if mat.shader == preload("res://modules/foundry-west/grass/turf.gdshader"):
				patches += 1
				for slot in ["albedo_tile", "normal_tile", "roughness_tile"]:
					var tile = mat.get_shader_parameter(slot)
					check(tile is Texture2D and tile.get_size() == Vector2(1024, 1024), slot)
	check(patches > 3, "ground, lawns and hills use grass")
	var survey = app.ui.get_child(-1).get_children().filter(func(node): return node.get_script() == preload("res://modules/foundry-west/map.gd"))
	check(survey.size() == 1, "map registered once")
	if survey.size() == 1:
		var map = survey[0]
		check(map.disc.size() == 96, "circular survey boundary")
		for vertex in map.disc:
			check(is_equal_approx(vertex.distance_to(map.CENTER), map.RADIUS), "rim is circular")
	check(player.bounds.size == Vector2(998, 498), "two sectors with safety margin")
	check(app.world_builder.environment_provider.footprints.size() == 50, "48 city and two farm buildings")
	player.use_input_actions = false
	player.sprint_input = true
	player.teleport(Vector3(0, 0.05, 0))
	player.move_input = Vector2.LEFT
	for tick in 2350:
		await physics_frame
		if tick == 1820:
			check(app.status.text.contains("outskirts"), "left city through west gate")
	check(player.position.x < -260 and player.is_on_floor(), "continuous traversal across sector seam")
	check(app.status.text.contains("Farmland"), "western region on HUD")
	player.teleport(Vector3(-190, 0.05, 24))
	for tick in 150:
		await physics_frame
	check(player.position.x > -198 and player.position.x < -197, "solid perimeter outside gate")
	for side in [-1, 1]:
		var origin := Vector3(-510, 65, side * 225)
		var ray := PhysicsRayQueryParameters3D.create(origin, origin + Vector3.DOWN * 70, 1)
		var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
		check(not hit.is_empty() and hit.position.y > 5, "hill supports physics on both banks")
	player.move_input = Vector2.UP
	for x in [-500, -497]:
		player.teleport(Vector3(x, 0.05, -14))
		for tick in 85:
			await physics_frame
		if x == -500:
			check(player.position.z < -20, "capsule enters through door")
		else:
			check(player.position.z > -18, "wall beside door blocks capsule")
	app.queue_free()
	await process_frame
	print("Foundry West: %d failures" % failures)
	quit(1 if failures else 0)
