extends SceneTree

## The island maps: land.gd is deterministic and seamless, follows each region, sinks into the sea
## at the rim and meets Foundry's level; the world-map module streams the 3 x 3 around the player,
## leaves Foundry West's maps alone, widens the walkable area and gives it back when switched off.

const App := preload("res://scripts/bootstrap.gd")
const Land := preload("res://modules/world-map/land.gd")
const ItemsClientTest := preload("res://tests/items_client_test.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func _init() -> void:
	# The land.
	var built := [Vector2i(3, 3), Vector2i(2, 3)]
	var land := Land.new(4242, built)
	var twin := Land.new(4242, built)
	var other := Land.new(9999, built)
	check(land.height(912.5, -640.0) == twin.height(912.5, -640.0) and land.height(912.5, -640.0) != other.height(912.5, -640.0), "the same seed gives the same land; another seed another")
	var worst := 0.0
	for z in range(-1700, 1700, 37):
		for edge in [-750.0, -250.0, 250.0, 750.0, 1250.0]:
			worst = maxf(worst, absf(land.height(edge - 0.01, z) - land.height(edge + 0.01, z)))
	check(worst < 0.05, "neighbouring maps meet without a step: %.3f m at worst" % worst)
	check(absf(land.height(-249.0, 120.0)) < 0.01 and absf(land.height(260.0, 40.0)) < 0.5, "ground next to Foundry's maps sits at its level")
	check(land.height(1740.0, 1740.0) <= Land.SEA_LEVEL and land.height(-1730.0, 0.0) <= Land.SEA_LEVEL, "the island's rim is under the sea")
	check(Land.biome_of("hardwood_desert") == "desert" and Land.biome_of("snowy_ridge") == "snow" and Land.biome_of("southwest_ocean_origin") == "ocean" and Land.biome_of("anything") == "grass", "regions pick their ground")
	var snow := Land.centre_of(Vector2i(5, 5))
	var farm := Land.centre_of(Vector2i(2, 2))
	check(land.height(snow.x, snow.y) > land.height(farm.x, farm.y) + 5.0, "the snowy ridge stands above the orchard farm")
	check(Land.map_at(0, 0) == Vector2i(3, 3) and Land.map_at(-300, 0) == Vector2i(2, 3) and Land.map_at(0, -600) == Vector2i(3, 4), "map numbering matches the server's (north is -z)")
	check(Land.pretty("hardwood_desert") == "Hardwood Desert", "region names read plainly")
	var mesh := land.mesh_of(Vector2i(5, 4))
	check(mesh.get_surface_count() == 1 and mesh.surface_get_array_len(0) == (Land.STEPS + 1) * (Land.STEPS + 1), "one map's ground is a 41 x 41 grid")
	var trees_a: Dictionary = land.trees_of(Vector2i(3, 6))
	var trees_b: Dictionary = twin.trees_of(Vector2i(3, 6))
	check(trees_a["spots"].size() > 0 and trees_a["spots"] == trees_b["spots"] and trees_a["pine"], "forest trees stand in the same places for everyone")
	check(land.trees_of(Vector2i(0, 0))["spots"].is_empty(), "no trees in the ocean")
	# In the game.
	await process_frame
	var app = App.new()
	root.add_child(app)
	for i in 4:
		await process_frame
	check(app.module_manager.get_state("world-map") == "enabled", "the world-map module is enabled")
	var maps = app.module_manager.modules["world-map"]["provider"]
	var world = ItemsClientTest.FakeWorld.new()
	maps.world_override = world
	app.show_game()
	await process_frame
	var city_bounds: Rect2 = app.player.bounds
	maps.app_tick(0.0, app)
	check(world.sent.size() == 1 and world.sent[0]["op"] == "join", "it joins the map channel")
	check(maps.loaded.is_empty(), "nothing is built before the season's seed arrives")
	world.handler.call({"op": "map", "season": 1, "seed": 777, "grid": 7, "cell": 500.0})
	maps.app_tick(0.0, app)
	check(maps.loaded.size() == 1 and app.player.bounds == maps.ISLAND, "then one map per frame, and the whole island is walkable")
	for i in 10:
		maps.app_tick(0.0, app)
	var around: Array = maps.loaded.keys()
	around.sort()
	check(around.size() == 7 and not Vector2i(3, 3) in around and not Vector2i(2, 3) in around, "around Foundry: 7 maps, leaving Foundry West's two alone: %s" % str(around))
	check(app.world_root.find_child("Sea", true, false) != null, "the sea surrounds the island")
	var label: Label = app.ui.find_child("PlaceLabel", true, false)
	check(label != null and label.text.begins_with("FOUNDRY CITY") and "Safe" in label.text, "the label names Foundry City and says it is safe: %s" % (label.text if label else ""))
	# Walk east into the wilds.
	app.player.global_position = Vector3(1050.0, 30.0, -20.0)
	for i in 12:
		maps.app_tick(0.0, app)
	around = maps.loaded.keys()
	check(around.size() == 9 and Vector2i(5, 3) in around and not Vector2i(3, 2) in around, "out east the 3 x 3 follows the player and the old maps are freed")
	check("Wilds" in label.text and "danger 2" in label.text, "the label shows the danger rising: %s" % label.text)
	var outskirts: Node3D = maps.loaded[Vector2i(4, 3)]
	var wild: Node3D = maps.loaded[Vector2i(5, 3)]
	world.handler.call({"op": "map", "season": 2, "seed": 888})
	check(is_instance_valid(outskirts) and not outskirts.is_queued_for_deletion() and wild.is_queued_for_deletion(), "a new season remakes the generated maps but keeps the outskirts")
	await process_frame
	for i in 12:
		maps.app_tick(0.0, app)
	check(maps.loaded.size() == 9, "and builds the new ones")
	# Switched off.
	check(app.module_manager.disable("world-map"), "the world-map module switches off")
	await process_frame
	check(app.world_root.find_child("IslandMaps", true, false) == null and app.player.bounds == city_bounds and app.ui.find_child("PlaceLabel", true, false) == null, "the island, the label and the wider bounds are gone")
	quit(1 if failures > 0 else 0)
