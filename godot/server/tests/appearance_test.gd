extends SceneTree

# Appearance, server side: picked looks (body, skin, hair), worn gear and capes in the look, what
# everyone else is told, saving, bad input, and every part switched off. Uses the real items and
# equipment modules on stand-ins.
# Run: godot --headless --path godot/server --script tests/appearance_test.gd

const ItemsTest := preload("res://tests/items_test.gd")
const Items := preload("res://modules/items/server.gd")
const Gear := preload("res://modules/items/gear.gd")
const Events := preload("res://modkit/events.gd")
const PARTS := ["skin", "hair", "gear", "cape"]

var failures := 0


class Rig:
	var realtime := ItemsTest.FakeRealtime.new()
	var world := ItemsTest.FakeWorld.new()
	var services := ItemsTest.FakeServices.new()
	var store := ItemsTest.FakeStore.new()
	var events := Events.new()
	var looks
	var items
	var equipment
	var parts := {}


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ", message)


func _init() -> void:
	test_picks()
	test_bad_input()
	test_worn()
	test_parts_off()
	test_manifests()
	print("appearance test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)


func manifest(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://modules/%s/manifest.json" % path))


func context(rig: Rig, path: String) -> Dictionary:
	var about := manifest(path)
	return {"id": about["id"], "config": about["config"]["defaults"], "services": rig.services,
		"documents": rig.store, "events": rig.events}


func start(parts: Array = PARTS) -> Rig:
	var rig := Rig.new()
	rig.services.services = {"core.realtime": rig.realtime, "world.players": rig.world}
	rig.world.here = {1: "p_one", 2: "p_two"}
	rig.items = Items.new()
	check(rig.items.module_start(context(rig, "items")) == true, "items starts")
	rig.equipment = load("res://modules/items/equipment/server.gd").new()
	check(rig.equipment.module_start(context(rig, "items/equipment")) == true, "equipment starts")
	rig.looks = load("res://modules/appearance/server.gd").new()
	check(rig.looks.module_start(context(rig, "appearance")) == true, "appearance starts")
	for part: String in parts:
		rig.parts[part] = load(str(manifest("appearance/" + part)["entrypoint"])).new()
		check(rig.parts[part].module_start(context(rig, "appearance/" + part)) == true, part + " starts")
	return rig


func join(rig: Rig, peer_id: int, look: Variant = null) -> Variant:
	rig.items.realtime_join(peer_id, "", {"op": "join"})
	return rig.looks.realtime_join(peer_id, "", {"op": "join", "look": look})


func wear(rig: Rig, slot: String, model := 0, rarity := 0, kind := "", style := 0) -> void:
	var gear := Gear.make(slot, model, rarity, 10, RandomNumberGenerator.new(), [], kind)
	if style > 0:
		gear["style"] = style
	rig.items.add_gear(1, gear)
	var bag: Array = rig.items.bag_of(1)["slots"]
	check(rig.equipment.equip(1, bag.size() - 1) == "", "wears " + slot)


func test_picks() -> void:
	var rig := start()
	check(join(rig, 1, {"body": "female", "skin": "deep", "hair": "white"}) == true, "joins")
	var mine: Dictionary = rig.looks.look_of(1)
	check(mine["body"] == "female" and mine["skin"] == "deep" and mine["hair"] == "white", "the look picked at creation is used")
	check(rig.store.docs["look_p_one"] == {"body": "female", "skin": "deep", "hair": "white"}, "and saved with the character")
	join(rig, 2)
	check(rig.looks.look_of(2)["body"] == "male" and rig.looks.look_of(2)["skin"] == "tan", "a character with no picks gets the defaults")
	check(not rig.store.docs.has("look_p_two"), "defaults are not saved, so a first pick still counts later")
	check(rig.realtime.last(2, "looks")["list"][0]["look"]["body"] == "female", "a newcomer is told what others look like")
	check(rig.realtime.last(1, "look")["id"] == 2, "and others are told about the newcomer")
	rig.looks.realtime_leave(1, "")
	check(rig.realtime.last(2, "gone")["id"] == 1, "leaving is told")
	join(rig, 1, {"body": "male"})
	check(rig.looks.look_of(1)["body"] == "female", "a saved look wins over whatever a client sends when joining")
	rig.looks.realtime_message(1, "", {"op": "choose", "look": {"hair": "red"}})
	check(rig.looks.look_of(1)["hair"] == "red" and rig.looks.look_of(1)["skin"] == "deep", "changing one thing keeps the rest")
	for tone: String in ["olive", "chestnut", "porcelain", "ebony"]:
		var fresh := start()
		check(join(fresh, 1, {"skin": tone}) == true and fresh.looks.look_of(1)["skin"] == tone, "the %s skin tone can be picked" % tone)
	check(rig.realtime.last(2, "look")["look"]["hair"] == "red" and rig.store.docs["look_p_one"]["hair"] == "red", "the change is shown and saved")
	rig.looks.realtime_message(1, "", {"op": "choose", "look": {"hair": "black"}})
	check(rig.looks.look_of(1)["hair"] == "red", "changes sent too fast are ignored")
	rig.looks.players[1]["chose_ms"] = -10000
	rig.looks.change_later = false
	rig.looks.realtime_message(1, "", {"op": "choose", "look": {"hair": "black"}})
	check(rig.looks.look_of(1)["hair"] == "red", "with change_later off the look is fixed")


func test_bad_input() -> void:
	var rig := start()
	for bad: Variant in [null, 7, "male", [], {"body": 3}, {"body": "res://evil.glb"}, {"skin": "x".repeat(100000)}, {"gear": {"head": [0, 0]}}, {"hair": null}, {"body": "Ünï"}]:
		check(rig.looks.clean(bad) == {}, "refuses %s" % str(bad).left(40))
	check(rig.looks.realtime_join(1, "", {"op": "choose"}) is String, "must join first")
	check(rig.looks.realtime_join(9, "", {"op": "join"}) is String, "must be in the world")
	rig.looks.realtime_message(5, "", {"op": "choose", "look": {"body": "female"}})
	check(rig.looks.players.is_empty(), "a stranger's message does nothing")
	rig.store.docs["look_p_one"] = {"body": "dragon", "skin": 4}
	join(rig, 1)
	check(rig.looks.look_of(1)["body"] == "male" and rig.looks.look_of(1)["skin"] == "tan", "a damaged save falls back to the defaults")
	rig.store.broken = true
	rig.world.here[3] = "p_three"
	check(rig.looks.realtime_join(3, "", {"op": "join"}) is String, "an unreadable save refuses the join")


func test_worn() -> void:
	var rig := start()
	join(rig, 1)
	join(rig, 2)
	check(rig.looks.look_of(1)["gear"] == {} and not rig.looks.look_of(1).has("cape"), "nothing worn, nothing shown")
	var before: int = rig.realtime.ops(2, "look").size()
	wear(rig, "chassis", 1, 3)
	check(rig.realtime.ops(2, "look").size() == before + 1, "wearing a piece tells others once")
	check(rig.realtime.last(2, "look")["look"]["gear"] == {"chassis": [1, 3]}, "with its model and rarity and nothing else")
	wear(rig, "head", 2, 1, "", 5)
	check(rig.realtime.last(2, "look")["look"]["gear"] == {"chassis": [1, 3], "head": [2, 1, 5]}, "a later armour style is sent after the rarity; the first style is not")
	wear(rig, "cape", 0, 4)
	check(rig.realtime.last(2, "look")["look"]["cape"] == [0, 4], "a cape has its own slot and shows")
	wear(rig, "weapon", 0, 0, "sword")
	wear(rig, "offhand", 0, 0, "shield")
	check(rig.looks.look_of(1)["hold"] == {"main": "sword", "off": "shield"}, "what is held in each hand")
	before = rig.realtime.ops(2, "look").size()
	wear(rig, "module", 0, 2)
	check(rig.realtime.ops(2, "look").size() == before, "an amulet cannot be seen, so nobody is told")
	check(rig.equipment.unequip(1, "chassis") == "" and rig.equipment.unequip(1, "head") == "", "takes them off")
	check(rig.looks.look_of(1)["gear"] == {}, "and it stops showing")
	rig.equipment.strip(1)
	check(not rig.looks.look_of(1).has("cape") and rig.looks.look_of(1)["hold"] == {}, "losing everything (a death bag) shows too")


func test_parts_off() -> void:
	var bare := start([])
	join(bare, 1, {"body": "female", "skin": "deep"})
	check(bare.looks.look_of(1) == {"body": "female"}, "the parent works alone")
	var rig := start()
	join(rig, 1, {"skin": "deep"})
	join(rig, 2)
	wear(rig, "cape")
	rig.parts["cape"].module_stop({})
	check(not rig.realtime.last(2, "look")["look"].has("cape"), "a part switched off drops out of the look at once")
	rig.parts["skin"].module_stop({})
	check(not rig.looks.look_of(1).has("skin"), "so does a choice")
	check(rig.parts["skin"].module_start(context(rig, "appearance/skin")) == true and rig.looks.look_of(1)["skin"] == "deep", "and it comes back with what was picked")
	rig.equipment.module_stop({})
	check(rig.looks.look_of(1).get("gear", {}) == {}, "without equipment nothing worn shows")
	rig.looks.module_stop({})
	check(not rig.realtime.channels.has("looks"), "stopping frees the channel")
	var lone := Rig.new()
	check(load("res://modules/appearance/gear/server.gd").new().module_start(context(lone, "appearance/gear")) is String, "a part refuses to start without its parent")


func test_manifests() -> void:
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://modules/catalog.json"))
	for path: String in ["appearance", "appearance/gear", "appearance/skin", "appearance/hair", "appearance/cape"]:
		check(catalog.has("res://modules/%s/manifest.json" % path), path + " is in the catalog")
		check(ResourceLoader.exists(str(manifest(path)["entrypoint"])), path + " entrypoint exists")
