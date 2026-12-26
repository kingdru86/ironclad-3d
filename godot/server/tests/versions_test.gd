extends SceneTree

# Game versions: the Seasonal and Blitz parts, rates, rounds and what happens when a round ends
# (characters move to Eternal through the core API, players are signed out and told, guilds and
# the island map follow). Uses the real guild and world-map modules on stand-ins.
# Run: godot --headless --path godot/server --script tests/versions_test.gd

const ItemsTest := preload("res://tests/items_test.gd")
const GuildTest := preload("res://tests/guild_test.gd")
const Versions := preload("res://modules/versions/server.gd")
const Seasonal := preload("res://modules/versions/seasonal/server.gd")
const Blitz := preload("res://modules/versions/blitz/server.gd")
const Guild := preload("res://modules/guild/server.gd")
const WorldMap := preload("res://modules/world-map/server.gd")
const Events := preload("res://modkit/events.gd")

var failures := 0


class Realtime extends ItemsTest.FakeRealtime:
	var dropped := {}

	func disconnect_peer(peer_id: int, reason: String) -> void:
		dropped[peer_id] = reason


## The core API's move_characters over a small account table.
class Api:
	var accounts := {}
	var saves_fail := false

	func move_characters(from_world: String, to_world: String) -> Variant:
		if saves_fail:
			return null
		var moved: Array = []
		for user: String in accounts:
			for character: Dictionary in accounts[user]:
				if character["world"] == from_world:
					character["world"] = to_world
					moved.append({"user": user, "name": character["name"]})
		return moved


class Rig:
	var realtime := Realtime.new()
	var world := GuildTest.World.new()
	var services := ItemsTest.FakeServices.new()
	var events := Events.new()
	var api := Api.new()
	var store := ItemsTest.FakeStore.new()
	var versions
	var seasonal
	var blitz
	var guild
	var map
	var notices: Array = []


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ", message)


func _init() -> void:
	test_rounds_and_rates()
	test_round_end()
	test_parts_and_restart()
	print("versions test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)


func defaults(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))["config"]["defaults"]


func start(store: ItemsTest.FakeStore = null) -> Rig:
	var rig := Rig.new()
	if store != null:
		rig.store = store
	rig.services.services = {"core.api": rig.api, "core.realtime": rig.realtime, "world.players": rig.world}
	rig.versions = Versions.new()
	rig.versions.now_override = 1_000_000
	check(rig.versions.module_start({"id": "versions", "services": rig.services, "config": {}, "documents": rig.store, "events": rig.events}) == true, "versions start")
	rig.seasonal = Seasonal.new()
	check(rig.seasonal.module_start({"id": "versions-seasonal", "services": rig.services, "config": defaults("res://modules/versions/seasonal/manifest.json")}) == true, "the Seasonal part starts")
	rig.blitz = Blitz.new()
	check(rig.blitz.module_start({"id": "versions-blitz", "services": rig.services, "config": defaults("res://modules/versions/blitz/manifest.json")}) == true, "the Blitz part starts")
	rig.guild = Guild.new()
	check(rig.guild.module_start({"id": "guild", "services": rig.services, "config": {}, "documents": ItemsTest.FakeStore.new(), "events": rig.events}) == true, "guilds start")
	rig.map = WorldMap.new()
	check(rig.map.module_start({"id": "world-map", "services": rig.services, "config": {}, "documents": ItemsTest.FakeStore.new(), "events": rig.events}) == true, "the map starts")
	rig.events.subscribe("test", "notify.send", func(_topic, payload): rig.notices.append(payload))
	return rig


func enter(rig: Rig, peer_id: int, name: String, world: String) -> void:
	rig.world.here[peer_id] = "key_" + name
	rig.world.names[peer_id] = name
	rig.world.worlds[peer_id] = world
	check(rig.versions.realtime_join(peer_id, "user%d" % peer_id, {"op": "join"}) == true, "%s joins the versions channel" % name)
	rig.guild.realtime_join(peer_id, "user%d" % peer_id, {"op": "join"})


func test_rounds_and_rates() -> void:
	var rig := start()
	enter(rig, 1, "Aria", "Eternal")
	enter(rig, 2, "Bram", "Seasonal")
	enter(rig, 3, "Cass", "Blitz")
	check(rig.realtime.last(1, "round") == {"op": "round", "version": "Eternal"}, "Eternal players are told they play Eternal")
	var seasonal := rig.realtime.last(2, "round")
	check(seasonal.get("label") == "Season" and seasonal.get("number") == 1 and seasonal.get("seconds_left") == 90 * 86400, "Seasonal starts season 1 of 90 days: %s" % str(seasonal))
	var blitz := rig.realtime.last(3, "round")
	check(blitz.get("label") == "Round" and blitz.get("seconds_left") == 45 * 86400 and blitz.get("xp_rate") == 4.0 and blitz.get("drop_rate") == 4.0, "Blitz runs 45-day rounds (half a season) at 4x XP and 4x drops: %s" % str(blitz))
	check(rig.versions.xp_rate(1) == 1.0 and rig.versions.xp_rate(2) == 1.0 and rig.versions.xp_rate(3) == 4.0, "XP rates follow each player's version")
	check(rig.versions.drop_rate(1) == 1.0 and rig.versions.drop_rate(3) == 4.0, "drop rates follow each player's version")
	check(not rig.versions.add_version("Eternal", {}) and rig.versions.round_of("Eternal").is_empty(), "Eternal has no rounds")
	check(rig.versions.add_version("Odd", {"xp_rate": 999, "days": -5}) and rig.versions.rules["Odd"]["xp_rate"] == 10.0 and rig.versions.rules["Odd"]["days"] > 0.0, "silly settings are clamped")


func test_round_end() -> void:
	var rig := start()
	rig.api.accounts = {"user1": [{"name": "Aria", "world": "Eternal"}], "user2": [{"name": "Bram", "world": "Seasonal"}, {"name": "Bo", "world": "Seasonal"}],
		"user3": [{"name": "Cass", "world": "Blitz"}]}
	enter(rig, 1, "Aria", "Eternal")
	enter(rig, 2, "Bram", "Seasonal")
	enter(rig, 3, "Cass", "Blitz")
	rig.guild.players[2]["op_ms"] = -100000
	rig.guild.realtime_message(2, "user2", {"op": "create", "name": "Tide"})
	check(rig.guild.guild_of("key_Bram").get("world") == "Seasonal", "a Seasonal guild exists before the season ends")
	var season_before: int = rig.map.season_number()
	# Time passes: the tick ends Blitz's round first (45 days), Seasonal still runs.
	rig.versions.now_override += 46 * 86400
	rig.versions.realtime_tick(31.0)
	check(rig.api.accounts["user3"][0]["world"] == "Eternal" and rig.api.accounts["user2"][0]["world"] == "Seasonal", "after 46 days the Blitz round ended and only Blitz characters moved")
	check(rig.realtime.dropped.has(3) and not rig.realtime.dropped.has(2) and not rig.realtime.dropped.has(1), "online Blitz players are signed out to come back as Eternal")
	check(rig.versions.round_of("Blitz")["number"] == 2 and rig.versions.round_of("Blitz")["seconds_left"] == 45 * 86400, "Blitz round 2 starts at once")
	check(rig.notices.any(func(n): return n["to"] == "user3" and "Round 1 of Blitz has ended" in n["text"]), "Blitz players are told by notification")
	check(rig.map.season_number() == season_before, "a Blitz round does not reset the island")
	# The Seasonal end: characters, guilds and the map.
	var moved: int = rig.versions.end_round("Seasonal")
	check(moved == 2 and rig.api.accounts["user2"].all(func(c): return c["world"] == "Eternal"), "every Seasonal character moves to Eternal")
	check(rig.notices.filter(func(n): return n["to"] == "user2").size() == 1, "one notification per account, not per character")
	check(rig.guild.data["guilds"].values().all(func(g): return g["world"] == "Eternal"), "Seasonal guilds become Eternal guilds")
	check(rig.map.season_number() == season_before + 1, "the island gets new layouts for the new season")
	check(rig.versions.round_of("Seasonal")["number"] == 2, "season 2 starts")
	check(rig.versions.end_round("Nope") == -1, "an unknown version has no round to end")
	rig.api.saves_fail = true
	var told: int = rig.notices.size()
	check(rig.versions.end_round("Blitz") == -1 and rig.versions.round_of("Blitz")["number"] == 2 and rig.notices.size() == told,
		"when the accounts cannot be saved the round goes on, nobody moves and nobody is told")


func test_parts_and_restart() -> void:
	var rig := start()
	enter(rig, 3, "Cass", "Blitz")
	rig.blitz.module_stop({})
	check(rig.versions.xp_rate(3) == 1.0 and rig.versions.view("Blitz") == {"op": "round", "version": "Eternal"}, "with the Blitz part off, Blitz plays by Eternal's rules")
	rig.versions.now_override += 3 * 86400
	rig.versions.end_round("Seasonal")
	var again := start(rig.store)
	check(again.versions.round_of("Seasonal")["number"] == 2 and again.versions.round_of("Blitz")["number"] == 1, "round numbers survive a restart")
	check(int(again.store.docs["rounds"]["Blitz"]["ends"]) == 1_000_000 + 45 * 86400, "a running round keeps its end date across restarts")
	var broken := ItemsTest.FakeStore.new()
	broken.broken = true
	var refused := Versions.new()
	var services := ItemsTest.FakeServices.new()
	services.services = {"core.api": Api.new(), "core.realtime": Realtime.new(), "world.players": GuildTest.World.new()}
	check(refused.module_start({"id": "versions", "services": services, "config": {}, "documents": broken}) is String, "an unreadable save stops the module instead of being overwritten")
	var lonely := Seasonal.new()
	check(lonely.module_start({"id": "versions-seasonal", "services": ItemsTest.FakeServices.new(), "config": {}}) is String, "a part without its parent refuses to start")
