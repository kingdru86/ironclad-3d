extends SceneTree

# Spellbook: spells must be learned and belong to classes. Learning from a teacher checks class,
# level and gold; reading a spell book teaches without gold and uses up the book; books drop for
# the top damage dealer; the skills part refuses unlearned and other-class spells; MP drains.
# Run: godot --headless --path godot/server --script tests/spellbook_test.gd

const CombatTest := preload("res://tests/combat_test.gd")
const Combat := preload("res://modules/combat/server.gd")
const Classes := preload("res://modules/combat/classes/server.gd")
const Energy := preload("res://modules/combat/energy/server.gd")
const Skills := preload("res://modules/combat/skills/server.gd")
const Spellbook := preload("res://modules/combat/spellbook/server.gd")

var failures := 0


## Just enough of items.core: gold, part data per player, a bag of item ids.
class FakeItems:
	var gold := {}
	var data := {}
	var bags := {}
	var told: Array = []
	var parts := {}
	func add_part(id: String, part: Object) -> void:
		parts[id] = part
	func remove_part(id: String) -> void:
		parts.erase(id)
	func bag_of(peer_id: int) -> Dictionary:
		return {"slots": bags.get(peer_id, [])} if bags.has(peer_id) else {}
	func part_data(peer_id: int, part_id: String) -> Dictionary:
		if not bags.has(peer_id):
			return {}
		return data.get_or_add(peer_id, {}).get_or_add(part_id, {})
	func commit(_peer_id: int) -> void:
		pass
	func take_gold(peer_id: int, amount: int) -> bool:
		if int(gold.get(peer_id, 0)) < amount:
			return false
		gold[peer_id] = int(gold[peer_id]) - amount
		return true
	func add_item(peer_id: int, id: String, qty: int) -> int:
		for i in qty:
			bags[peer_id].append(id)
		return qty
	func send_to(peer_id: int, message: Dictionary) -> void:
		told.append([peer_id, message])


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func defaults(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))["config"]["defaults"]


func _initialize() -> void:
	var world := CombatTest.FakeWorld.new()
	var realtime := CombatTest.FakeRealtime.new()
	var services := CombatTest.FakeServices.new()
	var items := FakeItems.new()
	services.services = {"core.realtime": realtime, "world.players": world, "items.core": items}
	var combat := Combat.new()
	check(combat.module_start({"id": "combat", "services": services, "config": defaults("res://modules/combat/manifest.json")}) == true, "combat starts")
	services.services["combat.core"] = combat
	for row in [[Classes, "classes"], [Energy, "energy"], [Skills, "skills"]]:
		var part: Object = row[0].new()
		check(part.module_start({"id": "combat-" + row[1], "services": services, "config": defaults("res://modules/combat/%s/manifest.json" % row[1])}) == true, "%s starts" % row[1])
	var book := Spellbook.new()
	book.rng.seed = 5
	check(book.module_start({"id": "combat-spellbook", "services": services, "config": defaults("res://modules/combat/spellbook/manifest.json")}) == true, "the spellbook starts")
	check(book.spells.size() == 5 and items.parts.has("combat-spellbook"), "five spells, and it plugs into items too")

	# A Sorcerer (peer 1) and a Warrior (peer 2), both with bags.
	for row in [[1, "Sorcerer"], [2, "Warrior"]]:
		world.places[row[0]] = Vector3(0, 0.1, -60)
		world.classes[row[0]] = row[1]
		items.bags[row[0]] = []
		check(combat.realtime_join(row[0], "p%d" % row[0], {"op": "join"}) == true, "%s joins" % row[1])
	var ready: Array = realtime.ops(1, "ready")
	check(ready.size() == 1 and ready[0]["msg"]["spells"] == [], "a new character knows no spells")
	var raider: Dictionary = combat.mobs[0]
	raider["p"] = world.places[1] + Vector3(2, 0, 0)
	raider["hp"] = 100000.0
	var sorcerer: Dictionary = combat.fighters[1]
	check(_cast(combat, 1, "thunder", raider["id"], 1000) == "unlearned", "an unlearned spell cannot be cast")
	check(_cast(combat, 2, "thunder", raider["id"], 1000) == "class", "a Warrior can never cast Thunder")

	# Learning from a teacher.
	check(book.learn(2, "thunder", true) == "class", "a Warrior cannot learn Thunder")
	check(book.learn(1, "shock_burst", true) == "level", "Shock Burst needs level 3")
	check(book.learn(1, "nope", true) == "spell", "an unknown spell is refused")
	realtime.sent.clear()
	check(book.learn(1, "thunder", true) == "" and book.known(1) == ["thunder"], "a level 1 Sorcerer learns Thunder for free")
	check(realtime.ops(1, "spells").size() == 1 and realtime.ops(1, "spells")[0]["msg"]["known"] == ["thunder"], "and is told")
	check(book.learn(1, "thunder", true) == "known", "a spell is learned once")
	sorcerer["level"] = 3
	items.gold[1] = 20
	check(book.learn(1, "shock_burst", true) == "gold" and book.known(1) == ["thunder"], "without 50 gold, no Shock Burst")
	items.gold[1] = 70
	check(book.learn(1, "shock_burst", true) == "" and items.gold[1] == 20 and book.known(1) == ["thunder", "shock_burst"], "50 gold teaches Shock Burst")
	var offered: Array = book.offer_for(1)
	check(offered.size() == 2 and offered.all(func(r): return r["known"]), "the teacher lists the Sorcerer's two spells, both known")
	check(book.offer_for(2).is_empty(), "the stock spells are not for Warriors")

	# Casting drains MP: 100 MP, 20 a Thunder, a slow refill.
	sorcerer["energy"] = 100.0
	var casts := 0
	for i in 8:
		var said: Variant = _cast(combat, 1, "thunder", raider["id"], 2000 + i * 2600)
		if said == "":
			casts += 1
	check(casts == 5 and float(sorcerer["energy"]) < 20.0, "five Thunders (20 MP each) empty a full 100 MP (%d cast, %.0f left)" % [casts, float(sorcerer["energy"])])
	check(_cast(combat, 1, "thunder", raider["id"], 30000) == "energy", "then there is not enough MP")

	# Spell books: reading one teaches without gold; a book for the wrong class is refused.
	var cleric_book := {"use": "spell_book", "teaches": "heal"}
	check(book.items_use(1, {}, cleric_book) == "class", "a Sorcerer cannot learn Heal from a book")
	world.classes[3] = "Cleric"
	world.places[3] = Vector3(0, 0.1, -60)
	items.bags[3] = []
	combat.realtime_join(3, "p3", {"op": "join"})
	check(book.items_use(3, {}, cleric_book) == true and book.known(3) == ["heal"], "a Cleric reads a Heal book and knows it")
	check(book.items_use(3, {}, {"use": "heal_potion"}) == null, "other items are not the spellbook's")

	# Book drops: one the top damage dealer's class can use and does not know yet.
	book.book_chance = {"regular": 1.0}
	combat.fighters[3]["level"] = 5
	book.combat_monster_killed({"kind": {"tier": "regular"}, "hurt_by": {3: 50.0, 1: 10.0}})
	check(items.bags[3] == ["book_repair_pulse"], "a Cleric finds a Repair Pulse book (%s)" % str(items.bags[3]))
	book.combat_monster_killed({"kind": {"tier": "regular", "no_reward": true}, "hurt_by": {3: 50.0}})
	check(items.bags[3].size() == 1, "monsters that give nothing drop no books")

	# Every snapshot carries the known spells; switched off, the skills part allows any skill.
	check(book.combat_snapshot_me(sorcerer)["spells"] == ["thunder", "shock_burst"], "snapshots list the known spells")
	book.module_stop({})
	check(_cast(combat, 3, "repair_pulse", raider["id"], 90000) == "", "with the spellbook off, skills are unrestricted")
	combat.module_stop({})
	print("spellbook test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)


func _cast(combat: Combat, peer_id: int, skill: String, target: int, now_ms: int) -> Variant:
	var skills: Object = combat.parts["combat-skills"]
	return skills.combat_message(peer_id, combat.fighters[peer_id], {"op": "skill", "id": skill, "target": target}, now_ms)
