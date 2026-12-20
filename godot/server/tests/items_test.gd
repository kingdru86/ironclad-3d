extends SceneTree

# The items parent (bag, gold, saving, the "items.core" service) and its parts rarity and potions,
# with stand-ins for the realtime transport, the "world.players" service, the document store and the
# combat service, so every number is exact.
# Run: godot --headless --path godot/server --script tests/items_test.gd

const Rules := preload("res://modules/items/rules.gd")
const Items := preload("res://modules/items/server.gd")
const Rarity := preload("res://modules/items/rarity/server.gd")
const Potions := preload("res://modules/items/potions/server.gd")
const Loot := preload("res://modules/items/loot/server.gd")

var failures := 0


class FakeRealtime:
	var sent: Array = []
	var channels := {}

	func register_channel(_owner: String, channel: String, handler: Object) -> bool:
		if channels.has(channel):
			return false
		channels[channel] = handler
		return true

	func unregister_channel(channel: String) -> void:
		channels.erase(channel)

	func send(peer_id: int, channel: String, message: Dictionary, _reliable := true) -> bool:
		sent.append({"to": peer_id, "ch": channel, "msg": message})
		return true

	func ops(peer_id: int, op: String) -> Array:
		return sent.filter(func(entry): return entry["to"] == peer_id and entry["msg"].get("op") == op)

	func last(peer_id: int, op: String) -> Dictionary:
		var found := ops(peer_id, op)
		return {} if found.is_empty() else found[found.size() - 1]["msg"]


class FakeWorld:
	var here := {}

	func in_world(peer_id: int) -> bool:
		return here.has(peer_id)

	func key_of(peer_id: int) -> String:
		return str(here.get(peer_id, ""))


## Answers the way the real module_document_store does: {"ok", "data"}.
class FakeStore:
	var docs := {}
	var writes := 0
	var broken := false

	func read_document(key: String, fallback: Dictionary) -> Dictionary:
		if broken:
			return {"ok": false}
		return {"ok": true, "data": docs.get(key, fallback.duplicate(true))}

	func write_document(key: String, value: Dictionary) -> bool:
		writes += 1
		docs[key] = value.duplicate(true)
		return true


class FakeServices:
	var services := {}

	func get_service(name: String) -> Object:
		return services.get(name)

	func register(_owner: String, name: String, service: Object) -> bool:
		if services.has(name):
			return false
		services[name] = service
		return true


class FakeVitality:
	var alive := true
	var drunk := 0

	func use_heal_potion(_peer_id: int) -> float:
		if not alive:
			return 0.0
		drunk += 1
		return 60.0


class FakeEnergy:
	var drunk := 0

	func use_mana_potion(_peer_id: int) -> bool:
		drunk += 1
		return true


class FakeCombat:
	var parts := {}

	func add_part(id: String, part: Object) -> void:
		parts[id] = part

	func remove_part(id: String) -> void:
		parts.erase(id)


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ", message)


func _init() -> void:
	test_rules()
	test_module()
	test_rarity()
	test_potions()
	test_loot()
	test_parts_off_and_saving()
	test_manifests()
	print("items test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)


func shipped() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://modules/items/manifest.json"))["config"]["defaults"]


class Rig:
	var items
	var realtime := FakeRealtime.new()
	var world := FakeWorld.new()
	var store := FakeStore.new()
	var services := FakeServices.new()
	var combat := FakeCombat.new()
	var rarity
	var potions


func start(with_store := true, with_combat := true, with_parts := true) -> Rig:
	var rig := Rig.new()
	rig.services.services = {"core.realtime": rig.realtime, "world.players": rig.world}
	if with_combat:
		rig.services.services["combat.core"] = rig.combat
	rig.items = Items.new()
	var context := {"id": "items", "services": rig.services, "config": shipped()}
	if with_store:
		context["documents"] = rig.store
	var result: Variant = rig.items.module_start(context)
	check(typeof(result) == TYPE_BOOL and result, "items starts: %s" % str(result))
	if with_parts:
		rig.rarity = Rarity.new()
		check(rig.rarity.module_start({"id": "items-rarity", "services": rig.services, "config": {}}) == true, "rarity starts")
		rig.potions = Potions.new()
		check(rig.potions.module_start({"id": "items-potions", "services": rig.services, "config": {}}) == true, "potions start")
	return rig


func join(rig: Rig, peer_id: int, key := "p_one") -> Variant:
	rig.world.here[peer_id] = key
	return rig.items.realtime_join(peer_id, "user", {"op": "join"})


func test_rules() -> void:
	var defs := {"heal_potion": {"stack": 99}, "blade": {"stack": 1}}
	var bag := Rules.clean_bag({"gold": 9e12, "uid": -5, "slots": [{"id": "blade", "qty": 1, "uid": 7}, {"id": "", "qty": 1}, 42,
		{"id": "heal_potion", "qty": 1e9, "uid": 3, "enhance": 5, "evil": "x"}]}, 30)
	check(bag["gold"] == Rules.MAX_GOLD, "saved gold is clamped")
	check(bag["slots"].size() == 2 and bag["uid"] == 8, "broken slots are dropped and the uid counter moves past the saved ones")
	check(bag["slots"][1]["qty"] == Rules.MAX_QTY and not bag["slots"][1].has("evil") and bag["slots"][1]["enhance"] == 5, "quantities are clamped and unknown keys are dropped")
	check(Rules.clean_bag("nonsense", 30)["slots"].is_empty() and Rules.clean_bag({"slots": "x"}, 30)["gold"] == 0, "garbage reads as an empty bag")
	check(Rules.clean_bag({"slots": [{"id": "a"}, {"id": "b"}, {"id": "c"}]}, 2)["slots"].size() == 2, "a saved bag never exceeds the capacity")
	var fresh := Rules.clean_bag({}, 3)
	check(Rules.add(fresh, defs, "heal_potion", 150, 3) == 150 and fresh["slots"].size() == 2, "150 potions fill a 99 stack and a 51 stack")
	check(Rules.add(fresh, defs, "heal_potion", 10, 3) == 10 and fresh["slots"][1]["qty"] == 61, "new potions top up the open stack first")
	check(Rules.add(fresh, defs, "blade", 5, 3) == 1 and fresh["slots"].size() == 3, "only one blade fits when one slot is left")
	check(Rules.add(fresh, defs, "blade", 1, 3) == 0, "a full bag takes nothing")
	check(Rules.add(fresh, defs, "mystery", 1, 4) == 1, "an unknown item takes a slot of its own")
	check(Rules.add(fresh, defs, "heal_potion", 0, 5) == 0 and Rules.add(fresh, defs, "heal_potion", -3, 5) == 0, "zero or negative amounts add nothing")
	check(Rules.take(fresh, 0, 99) == 99 and fresh["slots"][0]["id"] == "heal_potion", "taking a whole stack removes the slot")
	check(Rules.take(fresh, 9, 1) == 0 and Rules.take(fresh, -1, 1) == 0 and Rules.take(fresh, 0, 0) == 0, "bad slots and amounts take nothing")
	var rich := {"gold": Rules.MAX_GOLD - 5, "uid": 1, "slots": []}
	check(Rules.add_gold(rich, 100) == 5 and rich["gold"] == Rules.MAX_GOLD, "gold stops at the cap")
	check(Rules.add_gold(rich, -Rules.MAX_GOLD * 2) == -Rules.MAX_GOLD and rich["gold"] == 0, "gold never goes below zero")


func test_module() -> void:
	var rig := start()
	check(rig.items.realtime_join(1, "user", {"op": "join"}) is String, "joining before entering the world is refused")
	rig.world.here[1] = ""
	check(rig.items.realtime_join(1, "user", {"op": "join"}) is String, "a player with no character key is refused")
	check(join(rig, 1) == true and rig.items.realtime_join(2, "u", {"op": "nope"}) is String, "join needs the join op")
	var bag: Dictionary = rig.realtime.last(1, "bag")
	check(bag["gold"] == 0 and bag["capacity"] == 30 and bag["slots"].is_empty(), "a new character has an empty bag")
	check(rig.items.add_item(1, "heal_potion", 5) == 5 and rig.items.count_of(1, "heal_potion") == 5, "add_item puts potions in the bag")
	check(rig.items.add_item(9, "heal_potion", 1) == 0 and rig.items.add_gold(9, 10) == 0, "the service ignores players who have no bag")
	check(rig.items.add_gold(1, 250) == 250 and rig.items.gold_of(1) == 250, "add_gold adds")
	check(rig.items.take_gold(1, 300) == false and rig.items.gold_of(1) == 250, "take_gold takes nothing when short")
	check(rig.items.take_gold(1, 50) == true and rig.items.gold_of(1) == 200 and not rig.items.take_gold(1, 0), "take_gold takes exactly the amount")
	var view: Dictionary = rig.realtime.last(1, "bag")
	check(view["gold"] == 200 and view["slots"][0]["name"] == "Heal Potion" and view["slots"][0]["qty"] == 5 and view["slots"][0]["slot"] == 0, "the view shows names, quantities and slot numbers")
	check(view["slots"][0]["rarity"] == "common" and view["slots"][0]["bp"] == 1, "with the rarity part the view has rarity and BP")
	rig.items.realtime_message(1, "user", {"op": "discard", "slot": 0, "qty": 2})
	check(rig.items.count_of(1, "heal_potion") == 3, "discard throws items away")
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "discard", "slot": 4})
	check(rig.realtime.last(1, "denied").get("reason") == "slot", "discarding an empty slot is refused")
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "discard", "slot": "zero", "qty": 1})
	check(rig.realtime.last(1, "denied").get("reason") == "slot", "a text slot is refused")
	rig.items.realtime_message(1, "user", {"op": "bag"})
	check(rig.realtime.last(1, "denied").get("reason") == "busy", "ops faster than the limit are refused")
	OS.delay_msec(60)
	rig.items.add_item(1, "rusty_blade", 1)
	rig.items.realtime_message(1, "user", {"op": "use", "slot": 1})
	check(rig.realtime.last(1, "denied").get("reason") == "use", "a blade cannot be used")
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "use", "slot": 99})
	check(rig.realtime.last(1, "denied").get("reason") == "slot", "using a missing slot is refused")
	rig.items.realtime_message(77, "stranger", {"op": "bag"})
	check(rig.realtime.ops(77, "bag").is_empty(), "a player who never joined gets nothing")
	check(rig.services.register("other", "items.core", rig.items) == false, "the service name is taken once")
	rig.items.module_stop({})
	check(rig.realtime.channels.is_empty(), "stopping frees the channel")


func test_rarity() -> void:
	var def := {"rarity": "rare"}
	check(Rarity.battle_power({}, def) == 3, "a Rare item is 3 BP")
	check(Rarity.battle_power({"rarity": "mythic", "enhance": 9, "ga": 3, "sockets": 2}, def) == 26, "Mythic +9 with 3 GAs and 2 sockets: 5 + 9 + 6 + 6")
	check(Rarity.battle_power({"enhance": 99, "sockets": 9, "ga": 99}, def) == 3 + 12 + 6 + 10, "enhancement, sockets and affixes are capped")
	check(Rarity.battle_power({"rarity": "bogus"}, {}) == 1 and Rarity.rarity_of({"rarity": "bogus"}, {}) == "common", "an unknown rarity counts as common")
	check(Rarity.TABLE.keys() == ["common", "uncommon", "rare", "legendary", "mythic"] and Rarity.TABLE["mythic"]["bp"] == 5, "the five rarities run 1 to 5")


func test_potions() -> void:
	var rig := start()
	var vitality := FakeVitality.new()
	var energy := FakeEnergy.new()
	rig.combat.parts = {"vitality": vitality, "energy": energy}
	join(rig, 1)
	rig.items.add_item(1, "heal_potion", 2)
	rig.items.add_item(1, "mana_potion", 1)
	rig.items.realtime_message(1, "user", {"op": "use", "slot": 0})
	check(vitality.drunk == 1 and rig.items.count_of(1, "heal_potion") == 1, "a Heal Potion heals through combat and is used up")
	check(rig.realtime.last(1, "used").get("id") == "heal_potion", "the client is told what was used")
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "use", "slot": 1})
	check(energy.drunk == 1 and rig.items.count_of(1, "mana_potion") == 0, "a Mana Potion refills through combat")
	vitality.alive = false
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "use", "slot": 0})
	check(rig.items.count_of(1, "heal_potion") == 1 and rig.realtime.last(1, "denied").get("reason") == "unavailable", "a dead player keeps the potion")
	var lonely := start(true, false)
	join(lonely, 1)
	lonely.items.add_item(1, "heal_potion", 1)
	lonely.items.realtime_message(1, "user", {"op": "use", "slot": 0})
	check(lonely.items.count_of(1, "heal_potion") == 1, "with no combat module the potion is kept")


func test_parts_off_and_saving() -> void:
	var bare := start(true, true, false)
	join(bare, 1)
	bare.items.add_item(1, "heal_potion", 1)
	check(not bare.realtime.last(1, "bag")["slots"][0].has("bp"), "without the rarity part the view has no BP")
	bare.items.realtime_message(1, "user", {"op": "use", "slot": 0})
	check(bare.items.count_of(1, "heal_potion") == 1, "without the potions part nothing can be used")
	var rig := start()
	join(rig, 1, "p_saved")
	rig.items.add_item(1, "rusty_blade", 1)
	rig.items.add_gold(1, 40)
	check(rig.store.docs.has("bag_p_saved") and rig.store.docs["bag_p_saved"]["gold"] == 40, "the bag is saved under bag_<key> after a change")
	rig.items.realtime_leave(1, "user")
	check(rig.items.players.is_empty(), "leaving forgets the bag")
	join(rig, 2, "p_saved")
	check(rig.items.gold_of(2) == 40 and rig.items.count_of(2, "rusty_blade") == 1, "the bag comes back when the character returns")
	join(rig, 3, "p_saved")
	check(rig.items.players.size() == 1 and rig.items.gold_of(3) == 40 and not rig.items.players.has(2), "a second connection of the same character takes over the one bag")
	rig.store.broken = true
	var refused: Variant = join(rig, 4, "p_other")
	check(refused is String, "an unreadable store refuses the join instead of showing an empty bag")
	check(not rig.store.docs.has("bag_p_other"), "and nothing is written over the real bag")
	var memory_only := start(false)
	check(join(memory_only, 1) == true and memory_only.items.add_gold(1, 5) == 5, "with no store the bag still works for the session")
	var clash := start()
	var again := Items.new()
	check(again.module_start({"id": "items2", "services": clash.services, "config": shipped()}) is String, "a second items module cannot take the same channel")
	rig.items.module_stop({})


func test_manifests() -> void:
	for folder in ["items", "items/rarity", "items/potions", "items/loot"]:
		var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/%s/manifest.json" % folder))
		check(manifest.get("manifest_version") == 2 and manifest.get("entrypoint", "") != "" and FileAccess.file_exists(str(manifest["entrypoint"])), "%s: manifest and entrypoint exist" % folder)
		check(FileAccess.file_exists("res://modules/%s/README.md" % folder), "%s: has a README" % folder)
	var config := shipped()
	for id: String in config["items"]:
		check(not Rules.clean_def(config["items"][id]).is_empty(), "the shipped item %s is valid" % id)
	check(Rules.clean_def({"name": 5}).is_empty() and Rules.clean_def("x").is_empty(), "bad item definitions are refused")


func test_loot() -> void:
	var rig := start()
	join(rig, 1)
	join(rig, 2, "p_two")
	var loot := Loot.new()
	check(loot.module_start({"id": "items-loot", "services": rig.services, "config": {}}) == true, "loot starts")
	check(rig.combat.parts.has("items-loot"), "loot plugs into combat")
	check(loot.gold_for(10, "regular", 0.5) == 23, "level 10 regular: (3 + 20) gold at the middle of the spread")
	check(loot.gold_for(10, "regular", 0.0) == 17 and loot.gold_for(10, "regular", 1.0) == 29, "the spread is plus or minus a quarter")
	check(loot.gold_for(10, "boss", 0.5) == 184, "a boss pays 8 times a regular monster")
	check(loot.gold_for(10, "mystery", 0.5) == 23 and loot.gold_for(0, "regular", 0.5) == 5, "an unknown tier pays like regular and level 0 counts as 1")
	check(loot.gold_for(5, "regular", 7.0) == loot.gold_for(5, "regular", 1.0), "a bad roll is clamped")
	var mob := {"hurt_by": {1: 30.0, 2: 10.0}, "kind": {"level": 10, "tier": "regular"}}
	loot.rng.seed = 1
	var before: int = rig.items.gold_of(1) + rig.items.gold_of(2)
	loot.combat_monster_killed(mob)
	var paid: int = rig.items.gold_of(1) + rig.items.gold_of(2) - before
	check(paid >= 16 and paid <= 30, "a kill pays a regular level 10 monster's gold: %d" % paid)
	check(rig.items.gold_of(1) > rig.items.gold_of(2), "the player who did more damage gets more")
	var stranger := {"hurt_by": {9: 50.0}, "kind": {"level": 10, "tier": "regular"}}
	loot.combat_monster_killed(stranger)
	check(rig.items.gold_of(9) == 0, "a player with no bag is skipped without an error")
	var nobody: int = rig.items.gold_of(1)
	loot.combat_monster_killed({"hurt_by": {}, "kind": {}})
	loot.combat_monster_killed({"kind": {"level": 3}})
	check(rig.items.gold_of(1) == nobody, "a monster nobody hurt pays nothing")
	loot.module_stop({})
	check(not rig.combat.parts.has("items-loot"), "stopping unplugs it")
	var no_combat := start(true, false)
	check(Loot.new().module_start({"id": "items-loot", "services": no_combat.services, "config": {}}) is String, "loot refuses to start without combat")
