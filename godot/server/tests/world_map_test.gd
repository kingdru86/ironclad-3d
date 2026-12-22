extends SceneTree

# The world map: the island grid, danger tiers, seasons and the "map" channel.
# Run: godot --headless --path godot/server --script tests/world_map_test.gd

const ItemsTest := preload("res://tests/items_test.gd")
const WorldMap := preload("res://modules/world-map/server.gd")

var failures := 0


class BrokenStore extends ItemsTest.FakeStore:
	func _init() -> void:
		broken = true


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ", message)


func start(store) -> Array:
	var realtime := ItemsTest.FakeRealtime.new()
	var world := ItemsTest.FakeWorld.new()
	var services := ItemsTest.FakeServices.new()
	services.services = {"core.realtime": realtime, "world.players": world}
	var map = WorldMap.new()
	var started: Variant = map.module_start({"id": "world-map", "services": services, "config": {}, "documents": store})
	return [map, realtime, world, started]


func _init() -> void:
	# The grid.
	check(WorldMap.map_at(Vector3.ZERO) == Vector2i(3, 3), "Foundry's centre is map 3,3")
	check(WorldMap.map_at(Vector3(-260, 0, 0)) == Vector2i(2, 3) and WorldMap.map_at(Vector3(-240, 0, 0)) == Vector2i(3, 3), "west of x -250 is map 2,3")
	check(WorldMap.map_at(Vector3(0, 0, -600)) == Vector2i(3, 4) and WorldMap.map_at(Vector3(0, 0, 600)) == Vector2i(3, 2), "north (-z) raises the row")
	check(WorldMap.map_at(Vector3(1740, 0, -1740)) == Vector2i(6, 6) and WorldMap.map_at(Vector3(-99999, 0, 99999)) == Vector2i(0, 0), "the corners, and beyond the island clamps")
	var rings := []
	for column in 7:
		rings.append(WorldMap.ring_of(Vector2i(column, 3)))
	check(rings == [3, 2, 1, 0, 1, 2, 3], "rings rise towards the coast: %s" % str(rings))
	var hand := 0
	for column in 7:
		for row in 7:
			hand += 1 if WorldMap.is_hand_built(Vector2i(column, row)) else 0
	check(hand == 9, "9 maps are hand-built, 40 generated")
	check(WorldMap.tier_name(0) == "Safe" and WorldMap.tier_name(3) == "Deep wilds" and WorldMap.tier_name(99) == "Deep wilds", "tier names")
	# Seasons.
	var store := ItemsTest.FakeStore.new()
	var first: Array = start(store)
	var map = first[0]
	check(first[3] == true and map.season_number() == 1 and map.world_seed() > 0, "season 1 starts with a seed: %d" % map.world_seed())
	check(map.tier_at(Vector3(900, 0, 900)) == 2, "1 km out is the Wilds")
	var again: Array = start(store)
	check(again[0].world_seed() == map.world_seed() and again[0].season_number() == 1, "the season survives a restart")
	var other: Array = start(ItemsTest.FakeStore.new())
	check(other[0].world_seed() != map.world_seed(), "another world gets another seed")
	var broken := BrokenStore.new()
	var blocked: Array = start(broken)
	check(blocked[3] is String and broken.writes == 0, "an unreadable season is never overwritten")
	# The channel.
	var realtime = first[1]
	var world = first[2]
	check(map.realtime_join(1, "user1", {"op": "join"}) is String, "joining needs a character in the world")
	world.here[1] = "p_one"
	check(map.realtime_join(1, "user1", {"op": "hello"}) is String, "the first message must be join")
	check(map.realtime_join(1, "user1", {"op": "join"}) == true, "a player in the world joins")
	var sent: Dictionary = realtime.last(1, "map")
	check(sent["seed"] == map.world_seed() and sent["season"] == 1 and sent["grid"] == 7 and sent["cell"] == 500.0, "joining sends the season's seed and the grid")
	var old_seed: int = map.world_seed()
	check(map.new_season() == 2 and map.world_seed() != old_seed, "a new season brings a new seed")
	check(realtime.last(1, "map")["season"] == 2, "players in the world are told at once")
	check(start(store)[0].season_number() == 2, "and the new season is saved")
	map.realtime_leave(1, "user1")
	map.new_season()
	check(realtime.last(1, "map")["season"] == 2, "players who left are not told")
	print("world map test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
