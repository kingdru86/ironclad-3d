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
const Gear := preload("res://modules/items/gear.gd")
const Equipment := preload("res://modules/items/equipment/server.gd")
const StarterKit := preload("res://modules/items/starter-kit/server.gd")
const DeathBag := preload("res://modules/items/deathbag/server.gd")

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
	var where := {}

	func position_of(peer_id: int) -> Variant:
		return where.get(peer_id)

	func name_of(peer_id: int) -> String:
		return "Hero%d" % peer_id

	func class_of(_peer_id: int) -> String:
		return "Sorcerer"

	func in_world(peer_id: int) -> bool:
		return here.has(peer_id)

	func key_of(peer_id: int) -> String:
		return str(here.get(peer_id, ""))

	func user_of(peer_id: int) -> String:
		return "user%d" % peer_id if here.has(peer_id) else ""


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


class FakeRates:
	var rate := 1.0

	func drop_rate(_peer_id: int) -> float:
		return rate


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
	var fighters := {}
	var sent: Array = []

	## Like the real build_stats: a fixed class block, then every part's combat_stats.
	func build_stats(fighter: Dictionary) -> Dictionary:
		var stats := {"life": 300, "armor": 100.0, "damage": [20.0, 30.0], "crit": 0.05, "dodge": 0.03}
		for part: Object in parts.values():
			if part.has_method("combat_stats"):
				part.combat_stats(stats, fighter)
		return stats

	func sheet_for(fighter: Dictionary) -> Dictionary:
		return {"op": "sheet", "life": fighter["stats"]["life"]}

	func send(peer_id: int, message: Dictionary) -> void:
		sent.append([peer_id, message])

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
	test_gear()
	test_gear_in_bags()
	test_ground_loot()
	test_equipment()
	test_deathbag()
	test_weapons_and_hands()
	test_parts_off_and_saving()
	test_manifests()
	test_staff_give()
	test_starter_kit()
	print("items test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)


## A new character starts wearing a common level 1 weapon for its class, a chest piece and boots,
## once: coming back does not hand out another kit.
func test_starter_kit() -> void:
	var rig := start()
	rig.combat.fighters = {4: {"key": "p_four", "class": "Sorcerer", "level": 1, "hp": 100.0}}
	var equipment := Equipment.new()
	check(equipment.module_start({"id": "items-equipment", "services": rig.services, "config": {}}) == true, "equipment starts")
	var kit := StarterKit.new()
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/items/starter-kit/manifest.json"))["config"]["defaults"]
	check(kit.module_start({"id": "items-starter-kit", "services": rig.services, "config": config}) == true, "the starter kit starts")
	join(rig, 4, "p_four")
	var worn: Dictionary = equipment.worn_of(4)
	check(worn.get("weapon", {}).get("kind") == "staff" and worn.has("chassis") and worn.has("drive"), "a new Sorcerer wears a staff, a chest piece and boots: %s" % str(worn.keys()))
	check(worn.values().all(func(g): return int(g["level"]) == 1 and int(g["rarity"]) == 0), "all common, level 1")
	check(rig.realtime.last(4, "worn")["slots"].size() == 3, "the player is told what they wear")
	equipment.unequip(4, "weapon")
	kit.items_joined(4)
	check(not equipment.worn_of(4).has("weapon") and rig.items.bag_of(4)["slots"].filter(func(slot): return slot.has("gear")).size() == 1, "the kit is given once")


## The staff tool behind /v1/admin/items/give: a level 1 bow lands in the named player's bag.
func test_staff_give() -> void:
	var rig := start()
	join(rig, 7)
	var given: Dictionary = rig.items.staff_give("user7", "bow", 1, 0)
	var bag: Dictionary = rig.items.bag_of(7)
	var gear: Dictionary = {}
	for slot: Dictionary in bag["slots"]:
		if slot.has("gear"):
			gear = slot["gear"]
	check(given.get("ok", false) and gear.get("kind") == "bow" and gear.get("slot") == "weapon" and int(gear.get("level")) == 1 and int(gear.get("rarity")) == 0 and not gear.has("class"), "staff give puts a level 1 common bow in the bag: %s" % str(gear))
	check(rig.items.staff_give("user7", "laser", 1, 0).get("message") == "Unknown weapon or off-hand kind.", "unknown kinds are refused")
	var later: Dictionary = rig.items.staff_give("user9", "bow", 1, 4)
	check(later.get("ok", false) and later.get("waiting", false), "a gift for a player who is away waits for them")
	join(rig, 9, "p_nine")
	var arrived := false
	for slot: Dictionary in rig.items.bag_of(9)["slots"]:
		arrived = arrived or (slot.has("gear") and slot["gear"].get("kind") == "bow" and int(slot["gear"]["rarity"]) == 4)
	check(arrived and (rig.items._gifts("user9") as Array).is_empty(), "the waiting level 1 mythic bow arrives when they enter the world")
	check(int(rig.items.staff_give("user7", "quiver", 999, 99).get("level")) == Gear.ITEM_LEVEL_MAX, "level and rarity are clamped")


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
	return rig.items.realtime_join(peer_id, "user%d" % peer_id, {"op": "join"})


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
	# The optional "game.rates" service scales the gear-drop chance for the top damage dealer.
	var sure := Loot.new()
	check(sure.module_start({"id": "items-loot", "services": rig.services, "config": {"drop_chance": {"regular": 0.5}}}) == true, "a second loot starts")
	var rates := FakeRates.new()
	rig.services.services["game.rates"] = rates
	var dropped := func() -> int:
		var count := 0
		for i in 40:
			var before_drops: int = sure.ground.size()
			sure.combat_monster_killed({"hurt_by": {1: 10.0}, "kind": {"level": 5, "tier": "regular"}, "p": Vector3(i, 0, 0)})
			count += sure.ground.size() - before_drops
			sure.ground.clear()
		return count
	rates.rate = 0.0
	check(dropped.call() == 0, "a drop rate of 0 stops gear drops")
	rates.rate = 2.0
	check(dropped.call() == 40, "a drop rate of 2 turns a 50% chance into a sure drop")
	rig.services.services.erase("game.rates")
	var normal: int = dropped.call()
	check(normal > 5 and normal < 35, "without the service the normal chance applies: %d of 40" % normal)
	sure.module_stop({})
	var no_combat := start(true, false)
	check(Loot.new().module_start({"id": "items-loot", "services": no_combat.services, "config": {}}) is String, "loot refuses to start without combat")


func seeded(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func test_gear() -> void:
	check(is_equal_approx(Gear.level_multiplier(140), 1.0) and Gear.level_multiplier(1) < 0.05 and Gear.level_multiplier(999) == 1.0, "the item-level curve runs to 1.0 at level 140")
	check(Gear.level_multiplier(70) > Gear.level_multiplier(69), "higher item levels are stronger")
	# Rarity odds match the original's tables (100,000 rolls).
	var rng := seeded(7)
	var counts := {"regular": [0, 0, 0, 0, 0], "boss": [0, 0, 0, 0, 0]}
	for tier: String in counts:
		for i in 100000:
			counts[tier][Gear.roll_rarity(tier, rng)] += 1
	check(absf(counts["regular"][0] / 1000.0 - 45.0) < 1.0 and absf(counts["regular"][2] / 1000.0 - 20.0) < 1.0, "regular monsters: about 45%% Common, 20%% Rare: %s" % str(counts["regular"]))
	check(counts["regular"][4] > 40 and counts["regular"][4] < 200, "regular monsters: Mythic is about 1 in 1000: %d" % counts["regular"][4])
	check(counts["boss"][0] == 0 and absf(counts["boss"][3] / 1000.0 - 35.0) < 1.0, "bosses never drop Common and give 35% Legendary")
	check(Gear.roll_rarity("nonsense", seeded(1)) == Gear.roll_rarity("regular", seeded(1)), "an unknown tier rolls like regular")
	# Affix count and eligibility per rarity.
	for rarity in 5:
		var gear := Gear.make("hands", 1, rarity, 140, seeded(rarity))
		var types: Array = gear["affixes"].map(func(a): return a["type"])
		check(types.size() == [0, 1, 2, 3, 5][rarity], "%s gloves have %d affixes" % [Gear.RARITIES[rarity]["name"], types.size()])
		check(types.all(func(t): return Gear.pool("hands").has(t)), "every affix may roll on gloves")
		var unique := {}
		for type in types:
			unique[type] = true
		check(unique.size() == types.size(), "no affix rolls twice on one item")
	check(not Gear.pool("hands").has("reduction") and Gear.pool("chassis").has("reduction") and Gear.pool("hands").has("life"), "slot rules: Damage Reduction only on armour slots, Life anywhere")
	var mythic := Gear.make("chassis", 2, 4, 140, seeded(3))
	check(mythic["base"] == round(360 * 1.70) and mythic["name"] == "Astral Breastplate" and mythic["base_type"] == "armor", "a level 140 Mythic chest has 612 armour and the Astral name")
	check(is_equal_approx(Gear.affix_value("life", 4, 140), 1800.0) and is_equal_approx(Gear.affix_value("life", 2, 140), 540.0), "Life tops out at 1800 on Mythic and 540 on Rare")
	check(Gear.affix_value("life", 4, 1) < 50.0, "a level 1 Mythic is weak (about 41 Life)")
	var rare := Gear.make("weapon", 0, 2, 50, seeded(11))
	check(Gear.WEAPONS.has(rare.get("kind", "")) and rare["base_type"] == "damage" and rare["name"].begins_with("Azure "), "a weapon gets a weapon kind, damage and its rarity prefix: %s" % rare["name"])
	check(rare["sell"] == int((100 + 20 * 50) / 4), "it sells for (100 + 20 x level) / 4")
	check(Gear.battle_power(mythic) == 5 and Gear.battle_power({"rarity": 2, "enhance": 4, "sockets": 2}) == 13, "Battle Power: rarity + enhancement + 3 per socket")
	# Killer level +-7, class-bound items, hidden traits.
	rng = seeded(5)
	var low := 999
	var high := 0
	var bound := 0
	for i in 20000:
		var gear := Gear.roll("elite", 60, rng, ["Warrior", "Archer"])
		low = mini(low, gear["level"])
		high = maxi(high, gear["level"])
		if gear.has("class"):
			bound += 1
			check(gear["class"] in ["Warrior", "Archer"], "a class-bound item names a real class")
	check(low == 53 and high == 67, "item level is the killer's level +-7: %d..%d" % [low, high])
	check(bound > 300 and bound < 500, "about 2%% of drops are class-bound: %d of 20000" % bound)
	check(Gear.roll("regular", 1, seeded(2))["level"] >= 1 and Gear.roll("world", 140, seeded(2))["level"] <= 140, "item level stays within 1..140")
	# Armour styles: rolled on armour drops, kept on saved armour, shown in the name.
	var styles := {}
	var styled_rng := seeded(21)
	for i in 3000:
		var drop := Gear.roll("regular", 30, styled_rng)
		if Gear.ARMOUR.has(drop["slot"]):
			styles[int(drop["style"])] = true
		else:
			check(not drop.has("style"), "only armour has a style")
	check(styles.size() == Gear.STYLES, "armour drops come in all %d styles" % Gear.STYLES)
	var raven := Gear.clean({"slot": "chassis", "model": 1, "rarity": 2, "style": 3})
	check(raven["style"] == 3 and raven["name"] == "Azure Night Raven Breastplate", "a saved style is kept and names its set: %s" % raven["name"])
	check(not Gear.clean({"slot": "head", "style": 0}).has("style") and Gear.clean({"slot": "head", "style": 99})["style"] == 7 and not Gear.clean({"slot": "weapon", "style": 3}).has("style"), "style 0 is left out, too big is clamped, weapons have none")
	check(Gear.clean({"slot": "legs", "model": 2, "style": 7})["name"].ends_with("Solar Hierophant Greaves"), "the last cloth set is named")
	# Cleaning saved gear.
	check(Gear.clean({"slot": "nowhere"}).is_empty() and Gear.clean("x").is_empty(), "gear for an unknown slot is refused")
	var dirty := Gear.clean({"slot": "head", "rarity": 99, "level": -4, "base": 1e12, "affixes": [{"type": "life", "value": 50}, {"type": "made_up", "value": 9}, "junk"], "evil": 1})
	check(dirty["rarity"] == 4 and dirty["level"] == 1 and dirty["base"] == 100000 and dirty["affixes"].size() == 1 and not dirty.has("evil") and dirty["name"] == "Astral Helm", "saved gear is clamped and unknown affixes dropped")
	var shown := Gear.describe(mythic)
	check(shown["rarity_name"] == "Mythic" and shown["color"] == "#da7cff" and shown["lines"].size() == 5 and shown["base_name"] == "Armor", "the view has the rarity colour and one line per affix")


func test_gear_in_bags() -> void:
	var bag := Rules.clean_bag({}, 2)
	var gear := Gear.make("head", 0, 2, 20, seeded(4))
	check(Rules.add_gear(bag, gear, 2) and Rules.add_gear(bag, gear, 2) and not Rules.add_gear(bag, gear, 2), "each piece of gear takes its own slot until the bag is full")
	check(bag["slots"][0]["id"] == "gear" and bag["slots"][0]["qty"] == 1 and bag["slots"][0]["uid"] != bag["slots"][1]["uid"], "gear never stacks")
	check(not Rules.add_gear(Rules.clean_bag({}, 5), {"slot": "nowhere"}, 5), "broken gear is refused")
	var saved := Rules.clean_bag(JSON.parse_string(JSON.stringify(bag)), 30)
	check(saved["slots"].size() == 2 and saved["slots"][0]["gear"]["name"] == gear["name"] and saved["slots"][0]["gear"]["affixes"].size() == 2, "gear survives saving and loading")
	check(Rules.clean_bag({"slots": [{"id": "gear", "uid": 1}]}, 30)["slots"].is_empty(), "a gear slot without its record is dropped")
	var rig := start()
	join(rig, 1)
	check(rig.items.add_gear(1, gear) and rig.items.free_slots(1) == 29, "the service adds gear and counts free slots")
	var view: Dictionary = rig.realtime.last(1, "bag")["slots"][0]
	check(view["name"] == gear["name"] and view["rarity"] == "rare" and view["color"] == "#66b6ff" and view["bp"] == 3 and view["lines"].size() == 2, "the bag shows gear with its rarity, colour, BP and affix lines")
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "use", "slot": 0})
	check(rig.realtime.last(1, "denied").get("reason") == "use" and rig.items.free_slots(1) == 29, "gear cannot be used (equipping comes next)")
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "made_up"})
	check(rig.realtime.last(1, "denied").get("reason") == "op", "an op nobody knows is refused")
	check(rig.items.free_slots(77) == 0 and not rig.items.add_gear(77, gear), "players with no bag get nothing")


func test_ground_loot() -> void:
	var rig := start()
	join(rig, 1)
	join(rig, 2, "p_two")
	rig.world.where = {1: Vector3(10, 0, 10), 2: Vector3(10, 0, 12)}
	rig.combat.fighters = {1: {"level": 40}, 2: {"level": 5}}
	var loot := Loot.new()
	check(loot.module_start({"id": "items-loot", "services": rig.services, "config": {"drop_chance": {"regular": 1.0}, "owner_seconds": 60}}) == true, "loot starts with world positions")
	check(rig.items.parts.has("items-loot"), "loot also plugs into items for pickups")
	loot.rng.seed = 9
	loot.combat_monster_killed({"hurt_by": {1: 90.0, 2: 10.0}, "kind": {"level": 10, "tier": "regular"}, "p": Vector3(11, 0, 11)})
	check(loot.ground.size() == 1, "a kill with a 100% chance drops one piece of gear")
	var entry: Dictionary = loot.ground.values()[0]
	check(entry["owner"] == 1 and entry["gear"]["level"] >= 33 and entry["gear"]["level"] <= 47, "it belongs to the top damage dealer first and is rolled for their level (40 +-7)")
	var shown: Dictionary = rig.realtime.last(1, "drops")
	check(shown["list"].size() == 1 and shown["list"][0]["yours"] == true and shown["list"][0]["name"] == entry["gear"]["name"], "the owner is shown the drop as theirs")
	check(rig.realtime.last(2, "drops")["list"][0]["yours"] == false, "others see it but may not take it yet")
	var id: int = entry["id"]
	OS.delay_msec(60)
	rig.items.realtime_message(2, "user", {"op": "pickup", "drop": id})
	check(rig.realtime.last(2, "denied").get("reason") == "not_yours" and loot.ground.has(id), "someone else cannot take it during the owner's minute")
	rig.world.where[1] = Vector3(40, 0, 40)
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "pickup", "drop": id})
	check(rig.realtime.last(1, "denied").get("reason") == "far", "you must stand next to it")
	rig.world.where[1] = Vector3(11, 0, 12)
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "pickup", "drop": id})
	check(not loot.ground.has(id) and rig.items.count_of(1, "gear") == 1, "the owner picks it up into their bag")
	check(rig.realtime.last(1, "picked")["name"] == entry["gear"]["name"], "and is told what they got")
	check(rig.realtime.last(1, "drops")["list"].is_empty() and rig.realtime.last(2, "drops")["list"].is_empty(), "it disappears from everyone's ground")
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "pickup", "drop": id})
	check(rig.realtime.last(1, "denied").get("reason") == "gone", "it cannot be picked up twice")
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "pickup", "drop": "7"})
	check(rig.realtime.last(1, "denied").get("reason") == "gone", "a bad drop id is refused")
	# After the owner's window anyone may take it; a full bag keeps it on the ground.
	loot.owner_seconds = 0.0
	var free_id: int = loot.drop(Gear.make("legs", 0, 1, 10, seeded(1)), Vector3(10, 0, 12), 1)
	rig.items.capacity = rig.items.players[2]["bag"]["slots"].size()
	OS.delay_msec(60)
	rig.items.realtime_message(2, "user", {"op": "pickup", "drop": free_id})
	check(rig.realtime.last(2, "denied").get("reason") == "full" and loot.ground.has(free_id), "a full bag leaves it on the ground")
	rig.items.capacity = 30
	OS.delay_msec(60)
	rig.items.realtime_message(2, "user", {"op": "pickup", "drop": free_id})
	check(rig.items.count_of(2, "gear") == 1, "after the owner's window anyone can take it")
	# Expiry.
	loot.expire_seconds = 0.001
	loot.drop(Gear.make("legs", 0, 1, 10, seeded(1)), Vector3(10, 0, 12), 1)
	OS.delay_msec(5)
	loot.items_tick(1.1)
	check(loot.ground.is_empty(), "unclaimed drops vanish when their time runs out")
	# Chances by tier.
	loot.drop_chance = {"regular": 0.0, "boss": 1.0}
	loot.combat_monster_killed({"hurt_by": {1: 5.0}, "kind": {"level": 3, "tier": "regular"}, "p": Vector3(10, 0, 10)})
	check(loot.ground.is_empty(), "a 0% tier drops no gear")
	loot.combat_monster_killed({"hurt_by": {1: 5.0}, "kind": {"level": 3, "tier": "boss"}, "p": Vector3(10, 0, 10)})
	check(loot.ground.size() == 1 and loot.ground.values()[0]["gear"]["rarity"] >= 1, "a boss always drops, never Common")
	var far_view: int = rig.realtime.ops(1, "drops").size()
	rig.world.where[1] = Vector3(500, 0, 500)
	loot.items_tick(1.1)
	check(rig.realtime.last(1, "drops")["list"].is_empty(), "drops out of view are not sent")
	loot.items_tick(1.1)
	check(rig.realtime.ops(1, "drops").size() == far_view + 1, "an empty list is sent once, not every second")
	loot.module_stop({})
	check(not rig.items.parts.has("items-loot") and loot.ground.is_empty(), "switching off unplugs it and clears the ground")


func gear_with(slot: String, affixes: Array, base := 10, class_id := "", kind := "") -> Dictionary:
	if kind.is_empty():
		kind = "sword" if slot == "weapon" else ("shield" if slot == "offhand" else "")
	var gear := Gear.make(slot, 0, 0, 10, seeded(1), [], kind)
	gear["base"] = base
	gear["affixes"] = affixes
	if not class_id.is_empty():
		gear["class"] = class_id
	return gear


func test_equipment() -> void:
	var rig := start()
	rig.combat.fighters = {1: {"key": "p_one", "class": "Warrior", "level": 10, "hp": 300.0}}
	join(rig, 1)
	var equipment := Equipment.new()
	check(equipment.module_start({"id": "items-equipment", "services": rig.services, "config": {}}) == true, "equipment starts")
	check(rig.items.parts.has("items-equipment") and rig.combat.parts.has("items-equipment"), "it plugs into items and combat")
	check(rig.realtime.last(1, "worn")["slots"].is_empty(), "a player already in the world is told they wear nothing")
	var helm := gear_with("head", [{"type": "life", "value": 200.0}, {"type": "precision", "value": 3.0}], 40)
	var sword := gear_with("weapon", [{"type": "force", "value": 15.0}, {"type": "fire", "value": 20.0}], 50)
	rig.items.add_gear(1, helm)
	rig.items.add_gear(1, sword)
	rig.items.add_item(1, "heal_potion", 2)
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "equip", "slot": 0})
	var worn: Dictionary = rig.realtime.last(1, "worn")
	check(worn["slots"].has("head") and worn["slots"]["head"]["name"] == helm["name"] and rig.items.count_of(1, "gear") == 1, "equipping moves the helm from the bag to the head")
	var stats: Dictionary = rig.combat.fighters[1]["stats"]
	check(stats["life"] == 500 and is_equal_approx(stats["crit"], 0.08) and is_equal_approx(stats["armor"], 140.0), "the helm adds 200 Life, 3% crit and its 40 armour to combat")
	check(rig.combat.fighters[1]["hp"] == 300.0 and rig.combat.sent.back()[1]["op"] == "sheet", "life is kept and the sheet is refreshed")
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "equip", "slot": 0})
	stats = rig.combat.fighters[1]["stats"]
	check(stats["damage"] == [85.0, 95.0] and is_equal_approx(stats["resist_rating"]["fire"], 20.0), "the sword adds its 50 base and 15 damage to both ends, and 20 fire resistance")
	check(rig.realtime.last(1, "worn")["bp"] == 2, "Battle Power adds up over worn gear")
	# A swap: the worn helm comes back into the same bag slot the new one left.
	var helm2 := gear_with("head", [{"type": "evasion", "value": 2.0}], 5)
	rig.items.add_gear(1, helm2)
	var bag: Dictionary = rig.items.bag_of(1)
	var index: int = bag["slots"].size() - 1
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "equip", "slot": index})
	check(rig.items.count_of(1, "gear") == 1 and bag["slots"][index]["gear"]["name"] == helm["name"], "swapping puts the old helm where the new one was")
	stats = rig.combat.fighters[1]["stats"]
	check(stats["life"] == 300 and is_equal_approx(stats["dodge"], 0.05), "the old helm's stats leave and the new one's arrive")
	# Refusals.
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "equip", "slot": 0})
	check(rig.realtime.last(1, "denied")["reason"] == "not_gear", "potions cannot be worn")
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "equip", "slot": 99})
	check(rig.realtime.last(1, "denied")["reason"] == "slot", "a missing bag slot is refused")
	rig.items.add_gear(1, gear_with("legs", [], 5, "Archer"))
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "equip", "slot": rig.items.bag_of(1)["slots"].size() - 1})
	check(rig.realtime.last(1, "denied")["reason"] == "class", "an Archer-bound piece cannot be worn by a Warrior")
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "unequip", "worn": "legs"})
	check(rig.realtime.last(1, "denied")["reason"] == "empty", "nothing to take off")
	# Taking off needs a free bag slot.
	var before: int = rig.items.bag_of(1)["slots"].size()
	rig.items.capacity = before
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "unequip", "worn": "weapon"})
	check(rig.realtime.last(1, "denied")["reason"] == "full" and rig.realtime.last(1, "worn")["slots"].has("weapon"), "a full bag keeps the weapon worn")
	rig.items.capacity = 30
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "unequip", "worn": "weapon"})
	check(not rig.realtime.last(1, "worn")["slots"].has("weapon") and rig.items.bag_of(1)["slots"].size() == before + 1, "taking it off puts it back in the bag")
	var bare: Dictionary = rig.combat.fighters[1]["stats"]
	check(bare["damage"] == [8.0, 12.0] and bare["range"] <= 1.2, "and its damage is gone: bare fists hit for 40%% and reach 1.2 m (%s)" % str([bare["damage"], bare["range"]]))
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "equip", "slot": rig.items.bag_of(1)["slots"].size() - 1})
	check(rig.realtime.last(1, "worn")["slots"].has("weapon") and rig.combat.fighters[1]["stats"].get("range", 2.5) > 1.2, "a weapon in hand gives back the class's reach")
	# Saved with the bag, back after a reconnect, and nothing is ever duplicated.
	var total_gear: int = rig.items.count_of(1, "gear") + equipment.worn_of(1).size()
	rig.items.realtime_leave(1, "user")
	join(rig, 2, "p_one")
	rig.combat.fighters = {2: {"key": "p_one", "class": "Warrior", "level": 10, "hp": 300.0}}
	equipment.items_joined(2)
	check(equipment.worn_of(2).has("head") and rig.items.count_of(2, "gear") + equipment.worn_of(2).size() == total_gear, "what is worn comes back after a reconnect, with no item lost or doubled")
	check(is_equal_approx(rig.combat.fighters[2]["stats"]["dodge"], 0.05), "and counts in combat again")
	# Tampered saves are cleaned: a piece saved under the wrong slot is ignored.
	rig.items.part_data(2, "items-equipment")["worn"]["legs"] = gear_with("head", [], 99)
	check(not equipment.worn_of(2).has("legs"), "gear saved in the wrong slot is ignored")
	# Switching off removes the stats but keeps the gear saved.
	equipment.module_stop({})
	check(rig.combat.fighters[2]["stats"]["dodge"] == 0.03 and rig.items.part_data(2, "items-equipment")["worn"].has("head"), "switched off, worn gear adds nothing but stays saved")
	OS.delay_msec(60)
	rig.items.realtime_message(2, "user", {"op": "equip", "slot": 0})
	check(rig.realtime.last(2, "denied")["reason"] == "op", "and nothing can be equipped")
	# Affix mapping.
	var block := {"life": 100, "crit": 0.0}
	Equipment.add_affix(block, "critical", 50.0)
	Equipment.add_affix(block, "exposure", 8.0)
	Equipment.add_affix(block, "reduction", 14.0)
	Equipment.add_affix(block, "haste", 7.0)
	Equipment.add_affix(block, "physicalWard", 80.0)
	check(is_equal_approx(block["crit_damage"], 2.0) and is_equal_approx(block["vulnerable_multiplier"], 1.28) and is_equal_approx(block["damage_reduction"], 0.14), "percent affixes add to the real defaults as fractions")
	check(not block.has("attack_speed") and is_equal_approx(block["resist_rating"]["physical"], 80.0), "attack speed does nothing yet; physical resistance is a rating")
	var lonely := start(true, false)
	check(Equipment.new().module_start({"id": "items-equipment", "services": lonely.services, "config": {}}) == true, "equipment works without combat")


func test_deathbag() -> void:
	var rig := start()
	rig.combat.fighters = {1: {"key": "p_one", "class": "Warrior", "level": 10, "hp": 0.0}, 2: {"key": "p_two", "class": "Archer", "level": 10, "hp": 100.0}}
	join(rig, 1)
	join(rig, 2, "p_two")
	rig.world.where = {1: Vector3(50, 0, 50), 2: Vector3(51, 0, 50)}
	var equipment := Equipment.new()
	equipment.module_start({"id": "items-equipment", "services": rig.services, "config": {}})
	var store := FakeStore.new()
	var bag := DeathBag.new()
	check(bag.module_start({"id": "items-deathbag", "services": rig.services, "config": {}, "documents": store}) == true, "the death bag starts")
	check(rig.combat.parts.has("items-deathbag") and rig.items.parts.has("items-deathbag"), "it plugs into combat and items")
	var helm := gear_with("head", [{"type": "life", "value": 100.0}], 30)
	var sword := gear_with("weapon", [], 40)
	rig.items.add_gear(1, helm)
	rig.items.add_gear(1, sword)
	rig.items.add_item(1, "heal_potion", 7)
	rig.items.add_gold(1, 500)
	equipment.equip(1, 0)
	check(equipment.worn_of(1).has("head") and rig.items.bag_of(1)["slots"].size() == 2, "player one wears a helm and carries a sword and potions")
	bag.combat_player_killed(1, Vector3(50, 0, 50))
	check(rig.items.bag_of(1)["slots"].is_empty() and equipment.worn_of(1).is_empty(), "dying empties the bag and strips what is worn")
	check(rig.items.gold_of(1) == 500, "gold is kept")
	check(bag.remains.size() == 1 and bag.remains.values()[0]["items"].size() == 3, "everything lands in one set of remains")
	var lost: Dictionary = rig.realtime.last(1, "lost_items")
	check(lost["count"] == 3 and lost["minutes"] == 45, "the dead player is told what dropped and for how long")
	var near: Dictionary = rig.realtime.last(2, "remains_near")
	check(near["list"].size() == 1 and near["list"][0]["owner"] == "Hero1" and near["list"][0]["count"] == 3 and near["list"][0]["yours"] == false, "a player nearby sees Hero1's remains with 3 items")
	check(rig.realtime.last(1, "remains_near")["list"][0]["yours"] == true, "the owner sees them as theirs")
	check(store.docs.has("remains"), "remains are saved")
	var id: int = bag.remains.keys()[0]
	# Looting.
	rig.world.where[2] = Vector3(70, 0, 70)
	OS.delay_msec(60)
	rig.items.realtime_message(2, "user", {"op": "open_remains", "remains": id})
	check(rig.realtime.last(2, "denied")["reason"] == "far", "you must stand next to the remains")
	rig.world.where[2] = Vector3(51, 0, 50)
	OS.delay_msec(60)
	rig.items.realtime_message(2, "user", {"op": "open_remains", "remains": id})
	var opened: Dictionary = rig.realtime.last(2, "remains")
	check(opened["items"].size() == 3 and opened["owner"] == "Hero1" and opened["yours"] == false and opened["seconds_left"] > 2600, "opening shows the 3 items and the time left")
	var sword_at := -1
	for view: Dictionary in opened["items"]:
		if view.get("gear_slot") == "weapon":
			sword_at = view["slot"]
	OS.delay_msec(60)
	rig.items.realtime_message(2, "user", {"op": "take_remains", "remains": id, "index": sword_at})
	check(rig.items.count_of(2, "gear") == 1 and bag.remains[id]["items"].size() == 2, "another player takes the sword")
	OS.delay_msec(60)
	rig.items.realtime_message(2, "user", {"op": "take_remains", "remains": id, "index": 9})
	check(rig.realtime.last(2, "denied")["reason"] == "slot", "a missing item is refused")
	# The owner takes the rest after respawning and walking back; a full bag takes only what fits.
	rig.world.where[1] = Vector3(50, 0, 51)
	rig.items.capacity = 1
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "take_remains", "remains": id, "index": -1})
	check(rig.items.bag_of(1)["slots"].size() == 1 and bag.remains[id]["items"].size() == 1, "take all with one free slot takes one item and leaves the rest")
	rig.items.capacity = 30
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "take_remains", "remains": id, "index": -1})
	check(not bag.remains.has(id) and rig.items.bag_of(1)["slots"].size() == 2, "emptied remains disappear")
	OS.delay_msec(60)
	rig.items.realtime_message(1, "user", {"op": "open_remains", "remains": id})
	check(rig.realtime.last(1, "denied")["reason"] == "gone", "and cannot be opened again")
	# Nothing to drop: nothing is placed.
	rig.items.bag_of(2)["slots"] = []
	bag.combat_player_killed(2, Vector3(1, 0, 1))
	check(bag.remains.is_empty(), "dying with an empty bag leaves no remains")
	bag.combat_player_killed(1, null)
	check(bag.remains.is_empty() and rig.items.bag_of(1)["slots"].size() == 2, "a death with no position drops nothing")
	# Expiry and saving across a restart.
	rig.items.add_item(1, "heal_potion", 3)
	var carried: int = rig.items.bag_of(1)["slots"].size()
	bag.combat_player_killed(1, Vector3(50, 0, 50))
	var saved: Dictionary = store.docs["remains"]
	check(saved["remains"].size() == 1 and saved["remains"][0]["items"].size() == carried, "the remains and their items are saved")
	var again := DeathBag.new()
	again.module_start({"id": "items-deathbag-2", "services": rig.services, "config": {}, "documents": store})
	check(again.remains.size() == 1 and again.remains.values()[0]["items"].size() == carried and again.remains.values()[0]["p"] == Vector3(50, 0, 50), "remains come back after a restart")
	store.docs["remains"]["remains"][0]["gone_unix"] = Time.get_unix_time_from_system() - 5.0
	var late := DeathBag.new()
	late.module_start({"id": "items-deathbag-3", "services": rig.services, "config": {}, "documents": store})
	check(late.remains.is_empty(), "remains whose time ran out while the server was down are gone")
	var broken := FakeStore.new()
	broken.broken = true
	var safe := DeathBag.new()
	safe.module_start({"id": "items-deathbag-4", "services": rig.services, "config": {}, "documents": broken})
	safe.place([{"uid": 1, "id": "heal_potion", "qty": 1}], Vector3.ZERO, "x", "k")
	check(broken.writes == 0, "an unreadable save is never written over")
	again.module_stop({})
	late.module_stop({})
	safe.module_stop({})
	bag.expire_minutes = 0.0001
	bag.remains.values()[0]["gone_ms"] = Time.get_ticks_msec() - 1
	bag.items_tick(1.1)
	check(bag.remains.is_empty(), "remains vanish when their time runs out")
	bag.module_stop({})
	check(not rig.combat.parts.has("items-deathbag"), "switching off unplugs it")
	var lonely := start(true, false)
	check(DeathBag.new().module_start({"id": "items-deathbag", "services": lonely.services, "config": {}}) is String, "it needs combat")


func test_weapons_and_hands() -> void:
	# The tables.
	check(Gear.WEAPONS.size() == 14 and Gear.OFFHANDS.size() == 4, "14 weapon kinds and 4 off-hand kinds")
	check(Gear.WEAPONS.values().all(func(w): return w["power"] == float(w["hands"])), "one-handed weapons deal 1x damage and two-handed 2x")
	check(Gear.WEAPONS["sword"]["hands"] == 1 and Gear.WEAPONS["bow"]["hands"] == 2 and Gear.WEAPONS["staff"]["hands"] == 2, "swords are one-handed; bows and staves two-handed")
	var Classes = load("res://modules/combat/classes/server.gd")
	var Attributes = load("res://modules/combat/attributes/server.gd")
	var classes: Array = Classes.CLASSES.keys()
	classes.sort()
	var geared: Array = Gear.CLASS_GEAR.keys()
	geared.sort()
	check(classes.size() == 6 and classes == geared, "the 6 combat classes are exactly the 6 with gear rules: %s" % str(classes))
	check(classes.all(func(c): return Attributes.PROFILES.has(c)), "every class has an attribute profile")
	var passives: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/combat/skills/manifest.json"))["config"]["defaults"]["class_passives"]
	check(classes.all(func(c): return passives.has(c)), "every class has a passive")
	for class_id: String in Gear.CLASS_GEAR:
		var rules: Dictionary = Gear.CLASS_GEAR[class_id]
		check(rules["main"].all(func(k): return Gear.WEAPONS.has(k)) and rules["off"].all(func(k): return Gear.OFFHANDS.has(k)), "%s only names real kinds" % class_id)
		check((rules["main"] + rules["off"]).all(func(k): return Gear.class_allows(class_id, "main", k)), "%s may use its whole kit" % class_id)
		check(rules["dual"].all(func(k): return Gear.WEAPONS[k]["hands"] == 1), "%s only dual wields one-handed weapons" % class_id)
	# Drops lean toward the killer's class.
	var rng := seeded(12)
	var usable := 0
	for i in 2000:
		var kind := Gear.roll_kind("weapon", "Archer", rng)
		if kind in ["bow", "crossbow"]:
			usable += 1
	check(usable > 1200 and usable < 1420, "about 66%% (60%% + chance) of an Archer's weapon drops are bows or crossbows: %d of 2000" % usable)
	check(Gear.roll_kind("head", "Archer", rng) == "", "armour has no kind")
	var axe := Gear.make("weapon", 0, 3, 50, seeded(2), [], "greataxe")
	var plain := Gear.make("weapon", 0, 3, 50, seeded(2), [], "sword")
	check(axe["name"] == "Crimson Greataxe" and absi(axe["base"] - 2 * plain["base"]) <= 1, "a two-handed greataxe hits twice as hard as a sword: %d vs %d" % [axe["base"], plain["base"]])
	check(Gear.make("offhand", 1, 1, 10, seeded(1), [], "shield")["name"] == "Emerald Shield", "off-hand items are named by kind")
	# Old saves read medieval.
	var old := Gear.clean({"slot": "reactor", "rarity": 2, "level": 30, "name": "Azure Reactor", "base": 20})
	check(old["slot"] == "offhand" and old["kind"] == "orb" and old["name"] == "Azure Orb", "the old Core slot becomes an off-hand orb")
	var rail := Gear.clean({"slot": "weapon", "rarity": 2, "level": 30, "kind": "rail", "name": "Azure Rail Driver", "base": 20})
	check(rail["kind"] == "crossbow" and rail["name"] == "Azure Crossbow", "an old Rail Driver becomes a crossbow")
	check(Gear.clean({"slot": "weapon", "kind": "laser"})["kind"] == "sword", "an unknown weapon kind reads as a sword")
	# Equipping by class and hands.
	var rig := start()
	rig.combat.fighters = {1: {"key": "p_one", "class": "Warrior", "level": 10, "hp": 300.0}, 2: {"key": "p_two", "class": "Archer", "level": 10, "hp": 200.0},
		3: {"key": "p_three", "class": "Trojan", "level": 10, "hp": 200.0}}
	join(rig, 1)
	join(rig, 2, "p_two")
	join(rig, 3, "p_three")
	var equipment := Equipment.new()
	equipment.module_start({"id": "items-equipment", "services": rig.services, "config": {}})
	var last := func(peer: int) -> int: return rig.items.bag_of(peer)["slots"].size() - 1
	rig.items.add_gear(1, gear_with("weapon", [], 30, "", "sword"))
	rig.items.add_gear(1, gear_with("offhand", [], 20, "", "shield"))
	check(equipment.equip(1, 0) == "" and equipment.equip(1, 0) == "", "a Warrior wears a sword and a shield")
	rig.items.add_gear(1, gear_with("offhand", [], 20, "", "orb"))
	check(equipment.equip(1, last.call(1)) == "", "a Warrior may use an orb if he wants")
	rig.items.add_gear(1, gear_with("weapon", [], 40, "", "bow"))
	check(equipment.equip(1, last.call(1)) == "class", "bows are for Archers only")
	rig.items.add_gear(1, gear_with("offhand", [], 20, "", "quiver"))
	check(equipment.equip(1, last.call(1)) == "class", "quivers are for Archers only")
	rig.items.add_gear(1, gear_with("weapon", [], 60, "", "greatsword"))
	var before: int = rig.items.bag_of(1)["slots"].size()
	check(equipment.equip(1, last.call(1)) == "", "a Warrior can take up a greatsword")
	var worn: Dictionary = equipment.worn_of(1)
	check(worn["weapon"]["kind"] == "greatsword" and not worn.has("offhand"), "the greatsword fills both hands, so the shield comes off")
	check(rig.items.bag_of(1)["slots"].size() == before + 1, "the sword and the shield both went into the bag")
	var shield_at := -1
	for i in rig.items.bag_of(1)["slots"].size():
		if rig.items.bag_of(1)["slots"][i]["gear"]["kind"] == "shield":
			shield_at = i
	check(equipment.equip(1, shield_at) == "hands", "no shield while holding a greatsword")
	# A two-handed weapon with a full bag keeps the off-hand and refuses.
	var sword_at := -1
	for i in rig.items.bag_of(1)["slots"].size():
		if rig.items.bag_of(1)["slots"][i]["gear"]["kind"] == "sword":
			sword_at = i
	equipment.equip(1, sword_at)
	equipment.equip(1, shield_at if rig.items.bag_of(1)["slots"][shield_at]["gear"]["kind"] == "shield" else last.call(1))
	rig.items.capacity = rig.items.bag_of(1)["slots"].size()
	var big_at := -1
	for i in rig.items.bag_of(1)["slots"].size():
		if rig.items.bag_of(1)["slots"][i]["gear"]["kind"] == "greatsword":
			big_at = i
	check(equipment.worn_of(1).has("offhand") and equipment.equip(1, big_at) == "full", "with no room for the shield, the greatsword is refused")
	rig.items.capacity = 30
	# Archer: bow keeps the quiver; Archers may also take up a sword or a dagger.
	rig.items.add_gear(2, gear_with("offhand", [], 10, "", "quiver"))
	rig.items.add_gear(2, gear_with("weapon", [], 40, "", "bow"))
	check(equipment.equip(2, 0) == "" and equipment.equip(2, 0) == "", "an Archer wears a quiver and takes up a bow")
	check(equipment.worn_of(2).has("offhand") and equipment.worn_of(2)["weapon"]["kind"] == "bow", "the bow keeps the quiver")
	check(is_equal_approx(rig.combat.fighters[2]["stats"]["range"], 22.0), "a longbow shoots 22 m")
	rig.items.add_gear(2, gear_with("weapon", [], 40, "", "dagger"))
	check(equipment.equip(2, last.call(2)) == "" and equipment.worn_of(2)["weapon"]["kind"] == "dagger", "an Archer may switch to a dagger")
	# Trojan dual wield: a second sword in the off-hand counts at half.
	rig.items.add_gear(3, gear_with("weapon", [], 40, "", "sword"))
	rig.items.add_gear(3, gear_with("weapon", [], 40, "", "axe"))
	check(equipment.equip(3, 0) == "" and equipment.equip(3, 0, "off") == "", "a Trojan dual wields a sword and an axe")
	check(rig.combat.fighters[3]["stats"]["damage"] == [80.0, 90.0], "the off-hand axe adds half its 40: 20 + 40 + 20, 30 + 40 + 20")
	rig.items.add_gear(3, gear_with("weapon", [], 40, "", "wand"))
	check(equipment.equip(3, last.call(3), "off") == "class", "a Trojan cannot dual wield wands")
	rig.items.add_gear(1, gear_with("weapon", [], 40, "", "axe"))
	check(equipment.equip(1, last.call(1), "off") == "class", "a Warrior cannot dual wield")
	rig.items.add_gear(3, gear_with("weapon", [], 60, "", "greatsword"))
	check(equipment.equip(3, last.call(3), "off") == "hands", "a two-handed weapon never goes in the off-hand")
	equipment.module_stop({})
