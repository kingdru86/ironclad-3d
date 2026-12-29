extends SceneTree
## The village: talking (state-based lines, visits), buying and selling (gold, range, bag room),
## rest and cleanse, and the vault (per account and version, never lost on a failed read).

const ItemsTest := preload("res://tests/items_test.gd")
const Items := preload("res://modules/items/server.gd")
const Village := preload("res://modules/village/server.gd")
const Statuses := preload("res://modules/combat/statuses/server.gd")

var failures := 0


class World extends ItemsTest.FakeWorld:
	func world_of(_peer_id: int) -> String:
		return "Eternal"


class Energy:
	var restored := 0.0
	func restore(_peer_id: int, amount: float) -> bool:
		restored = amount
		return true


class Combat:
	var fighters := {1: {"level": 12, "hp": 10.0, "stats": {"life": 200.0}}}
	var parts := {"combat-energy": Energy.new(), "combat-statuses": Statuses}
	func heal_player(peer_id: int, amount: float) -> float:
		fighters[peer_id]["hp"] = minf(float(fighters[peer_id]["hp"]) + amount, 200.0)
		return amount


class Clock:
	var period := "day"
	func current_state() -> Dictionary:
		return {"period": period}


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _init() -> void:
	var realtime := ItemsTest.FakeRealtime.new()
	var world := World.new()
	var store := ItemsTest.FakeStore.new()
	var services := ItemsTest.FakeServices.new()
	var combat := Combat.new()
	var clock := Clock.new()
	services.services = {"core.realtime": realtime, "world.players": world, "combat.core": combat, "realism.clock": clock}
	var items := Items.new()
	var shipped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/items/manifest.json"))["config"]["defaults"]
	check(items.module_start({"id": "items", "services": services, "config": shipped, "documents": store}) == true, "items start")
	services.services["items.core"] = items
	var village := Village.new()
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/village/manifest.json"))["config"]["defaults"]
	check(village.module_start({"id": "village", "services": services, "config": config, "documents": store}) == true, "village starts")
	check(village.npcs.size() == 8, "8 townsfolk from the data file")
	world.here[1] = "hero"
	items.realtime_join(1, "user1", {"op": "join"})
	village.realtime_join(1, "user1", {"op": "join"})
	var listed: Array = realtime.last(1, "npcs").get("list", [])
	check(listed.size() == 8 and listed.all(func(n): return n.has("look") and n["at"] is Array), "joining lists everyone with where they stand and how they look")

	# Talking: far away is refused; close up, the line depends on visits, level and time of day.
	world.where[1] = Vector3(0, 0, 0)
	village.now_override = 1000
	village.realtime_message(1, "user1", {"op": "talk", "npc": "innkeeper"})
	check(realtime.last(1, "denied").get("reason") == "far", "you must stand near someone to talk")
	world.where[1] = Vector3(-18.2, 0, 0)
	village.now_override = 2000
	village.realtime_message(1, "user1", {"op": "talk", "npc": "innkeeper"})
	var first: Dictionary = realtime.last(1, "talk")
	check(first.get("line", "").begins_with("First time through") and "rest" in first.get("services", []) and first.has("vault"), "a first visit gets the welcome line and the services")
	village.now_override = 3000
	village.realtime_message(1, "user1", {"op": "talk", "npc": "innkeeper"})
	check(realtime.last(1, "talk").get("line", "").begins_with("You're making a name"), "a level 12 regular hears the level line")
	clock.period = "night"
	village.now_override = 4000
	village.realtime_message(1, "user1", {"op": "talk", "npc": "innkeeper"})
	check(realtime.last(1, "talk").get("line", "").begins_with("Lamps are lit"), "at night the line changes")
	check(Village.line_for({"lines": [{"text": "a"}, {"text": "b", "when": {"min_level": 5, "period": ["day"]}}]}, "day", 9, 0) == "b", "the most specific matching line wins")

	# Rest and cleanse.
	Statuses.apply(combat.fighters[1]["stats"], "burning", 4.0, 1.0)
	village.now_override = 5000
	village.realtime_message(1, "user1", {"op": "rest", "npc": "innkeeper"})
	check(float(combat.fighters[1]["hp"]) == 200.0 and combat.parts["combat-energy"].restored > 0.0 and realtime.last(1, "done").get("text", "").contains("restored"), "resting at the inn restores life and MP")
	world.where[1] = Vector3(11, 0, -16)
	village.now_override = 6000
	village.realtime_message(1, "user1", {"op": "cleanse", "npc": "elder"})
	check(not combat.fighters[1]["stats"].has("burning") and realtime.last(1, "done").get("text", "").contains("lifted"), "the Elder cleanses afflictions")
	village.now_override = 6500
	village.realtime_message(1, "user1", {"op": "talk", "npc": "elder"})
	check("teach" in realtime.last(1, "talk").get("services", []) and realtime.last(1, "talk").get("spells") == [], "the Elder teaches spells (none here without the spellbook)")
	village.now_override = 6700
	village.realtime_message(1, "user1", {"op": "learn", "npc": "elder", "spell": "thunder"})
	check(realtime.last(1, "denied").get("reason") == "unavailable", "without the spellbook there is nothing to learn")
	village.now_override = 7000
	village.realtime_message(1, "user1", {"op": "rest", "npc": "elder"})
	check(realtime.last(1, "denied").get("reason") == "service", "only the innkeeper offers rest")

	# Buying and selling at the smithy.
	world.where[1] = Vector3(13.5, 0, 1)
	village.now_override = 8000
	village.realtime_message(1, "user1", {"op": "buy", "npc": "blacksmith", "item": "bow_1"})
	check(realtime.last(1, "denied").get("reason") == "gold", "no gold, no bow")
	items.add_gold(1, 100)
	village.now_override = 9000
	village.realtime_message(1, "user1", {"op": "buy", "npc": "blacksmith", "item": "bow_1"})
	var gear: Array = items.bag_of(1)["slots"].filter(func(s): return s.has("gear"))
	check(items.gold_of(1) == 55 and gear.size() == 1 and gear[0]["gear"]["kind"] == "bow" and int(gear[0]["gear"]["level"]) == 1 and int(gear[0]["gear"]["rarity"]) == 0, "a level 1 common bow for 45 gold")
	village.now_override = 9100
	village.realtime_message(1, "user1", {"op": "sell", "npc": "blacksmith", "slot": 0})
	check(realtime.last(1, "denied").get("reason") == "busy", "orders closer than 150 ms apart are refused")
	village.now_override = 10000
	var bow_slot: int = items.bag_of(1)["slots"].find(gear[0])
	village.realtime_message(1, "user1", {"op": "sell", "npc": "blacksmith", "slot": bow_slot})
	check(items.gold_of(1) == 55 + 7 and items.bag_of(1)["slots"].filter(func(s): return s.has("gear")).is_empty(), "selling it back pays 7 gold (5 + 2 a level)")
	world.where[1] = Vector3(-13.7, 0, 11)
	village.now_override = 11000
	village.realtime_message(1, "user1", {"op": "buy", "npc": "merchant", "item": "heal_potion_5"})
	check(items.count_of(1, "heal_potion") == 0 and items.gold_of(1) == 62 and realtime.last(1, "denied").get("reason") == "gold", "62 gold is not enough for five potions at 70")
	items.add_gold(1, 100)
	village.now_override = 12000
	village.realtime_message(1, "user1", {"op": "buy", "npc": "merchant", "item": "heal_potion_5"})
	check(items.count_of(1, "heal_potion") >= 5, "five heal potions bought")

	# The vault: store, retrieve, kept per account and version.
	world.where[1] = Vector3(-18.2, 0, 0)
	var before := items.count_of(1, "heal_potion")
	var potion_slot := -1
	for index in items.bag_of(1)["slots"].size():
		if items.bag_of(1)["slots"][index].get("id") == "heal_potion":
			potion_slot = index
	village.now_override = 13000
	village.realtime_message(1, "user1", {"op": "store", "npc": "innkeeper", "slot": potion_slot})
	check(items.count_of(1, "heal_potion") < before and village._vault(1).size() == 1, "a stack goes into the vault")
	village.now_override = 14000
	village.realtime_message(1, "user1", {"op": "retrieve", "npc": "innkeeper", "index": 0})
	check(items.count_of(1, "heal_potion") == before and village._vault(1).is_empty(), "and comes back out whole")
	village.module_stop({})
	print("village test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
