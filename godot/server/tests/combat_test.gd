extends SceneTree

# The combat family (the `combat` parent and its sub-modules classes, critical, attack-speed, attributes, damage, defense
# and progression), with stand-ins for the realtime transport and the world-network
# "world.players" service so time and positions are exact: formulas, attack checks (safe
# zone, range, cooldown, bad input), monster aggro, chase, leash and respawn, player death
# and respawn, regeneration, snapshots, leaving, progression (XP curve, kill rewards split by
# damage, level-ups, saving and loading), and the parent alone, each part alone, a sibling
# missing and a part removed while running.
# Run: godot --headless --path godot/server --script tests/combat_test.gd

const Rules := preload("res://modules/combat/rules.gd")
const Combat := preload("res://modules/combat/server.gd")
const Classes := preload("res://modules/combat/classes/server.gd")
const Critical := preload("res://modules/combat/critical/server.gd")
const AttackSpeed := preload("res://modules/combat/attack-speed/server.gd")
const Progression := preload("res://modules/combat/progression/server.gd")
const Progress := preload("res://modules/combat/progression/rules.gd")
const Attributes := preload("res://modules/combat/attributes/server.gd")
const Damage := preload("res://modules/combat/damage/server.gd")
const Defense := preload("res://modules/combat/defense/server.gd")
const Vitality := preload("res://modules/combat/vitality/server.gd")
const Shields := preload("res://modules/combat/shields/server.gd")
const Energy := preload("res://modules/combat/energy/server.gd")
const Statuses := preload("res://modules/combat/statuses/server.gd")
const Skills := preload("res://modules/combat/skills/server.gd")
const Tiers := preload("res://modules/combat/tiers/server.gd")
const Thorns := preload("res://modules/combat/thorns/server.gd")
const Rebirth := preload("res://modules/combat/rebirth/server.gd")
const ALL_PARTS := ["classes", "critical", "attack-speed", "progression"]
## Every part the harness can start. ALL_PARTS stays the original four, which the older tests fight with;
## the attribute, damage and defense parts are added per test because they change every number.
const PART_SCRIPTS := {"classes": Classes, "critical": Critical, "attack-speed": AttackSpeed, "progression": Progression,
	"attributes": Attributes, "damage": Damage, "defense": Defense, "vitality": Vitality, "shields": Shields,
	"energy": Energy, "statuses": Statuses,
	"skills": Skills, "tiers": Tiers, "thorns": Thorns, "rebirth": Rebirth}

var failures := 0
## The parts the last start_module call started, by folder name.
var parts := {}


class FakeWorld:
	var places := {}
	var classes := {}
	var homes_sent: Array = []
	var keys := {}

	func in_world(peer_id: int) -> bool:
		return places.has(peer_id)

	func position_of(peer_id: int) -> Variant:
		return places.get(peer_id)

	func class_of(peer_id: int) -> String:
		return str(classes.get(peer_id, ""))

	func key_of(peer_id: int) -> String:
		return "" if not places.has(peer_id) else str(keys.get(peer_id, "p_char%d" % (100 + peer_id)))

	func name_of(_peer_id: int) -> String:
		return "Tester"

	func spawn_point() -> Vector3:
		return Vector3(0, 0.1, 4)

	func send_home(peer_id: int) -> bool:
		homes_sent.append(peer_id)
		places[peer_id] = spawn_point()
		return true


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


class FakeDocuments:
	var docs := {}
	var writes := 0
	var fail := false

	func read_document(key: String, fallback: Variant) -> Variant:
		return docs.get(key, fallback)

	func write_document(key: String, value: Variant) -> bool:
		if fail:
			return false
		writes += 1
		docs[key] = value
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


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	test_rules()
	test_module()
	test_carrion()
	test_progression()
	test_xp_rates()
	test_level_milestones()
	test_parts()
	test_stat_parts()
	test_life_parts()
	test_energy()
	test_statuses()
	test_skills()
	test_tiers()
	test_recovery_and_reflection()
	test_snapshots()
	test_rebirth()
	test_real_store()
	if failures == 0:
		print("PASS: combat parent and parts: rules, attacks, monsters, death, respawn, regeneration, snapshots, progression, attributes, damage buckets, realm defense, vitality, shields, energy, statuses, skills, tiers, thorns, kill and kit recovery, elemental damage, snapshots, class passives, parts alone and missing")
	quit(0 if failures == 0 else 1)


class FakeRates:
	func xp_rate(peer_id: int) -> float:
		return 3.0 if peer_id == 7 else 50.0


class MilestoneWorld:
	func user_of(_peer_id: int) -> String:
		return "ann"

	func name_of(_peer_id: int) -> String:
		return "Ann"

	func class_of(_peer_id: int) -> String:
		return "Warrior"


## Every 10th level and the cap are published for the activity feed; other levels are not.
func test_level_milestones() -> void:
	var progression := Progression.new()
	progression._world = MilestoneWorld.new()
	progression._events = preload("res://modkit/events.gd").new()
	var seen: Array = []
	progression._events.subscribe("test", "activity.milestone", func(_topic, payload): seen.append(payload["title"]))
	progression._milestone(1, 8, 9)
	progression._milestone(1, 9, 10)
	progression._milestone(1, 18, 23)
	progression._milestone(1, 135, 140)
	check(seen == ["Reached level 10", "Reached level 20", "Reached level 140"], "level milestones every 10 and at the cap: %s" % str(seen))


## The optional "game.rates" service multiplies XP; without it the rate is 1, and silly rates are capped.
func test_xp_rates() -> void:
	var progression := Progression.new()
	progression._services = FakeServices.new()
	check(progression._xp_rate(7) == 1.0, "without a game.rates service XP is not multiplied")
	progression._services.services["game.rates"] = FakeRates.new()
	check(progression._xp_rate(7) == 3.0 and progression._xp_rate(8) == 10.0, "game.rates multiplies XP per player, capped at 10")


## A class stat block from combat-classes, scaled to `level`.
func class_stats(class_id: String, level: int = 1) -> Dictionary:
	return Rules.scaled(Classes.new().combat_class(class_id)["stats"], level)


func test_rules() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	check(Classes.CLASSES.keys() == ["Warrior", "Trojan", "Archer", "Sorcerer", "Paladin", "Cleric"], "the six classes")
	check(Classes.new().combat_class("Mage")["id"] == "Sorcerer", "an old Mage reads as a Sorcerer")
	check(class_stats("Nobody")["armor"] == Classes.CLASSES["Warrior"]["armor"], "unknown classes fight as Warriors")
	check(Classes.new().combat_class("Nobody")["id"] == "Warrior", "unknown classes are reported as Warriors")
	check(is_equal_approx(Rules.level_multiplier(1), 1.0) and is_equal_approx(Rules.level_multiplier(11), 1.04), "level multiplier")
	check(class_stats("Warrior", 11)["life"] == int(round(260 * 1.04)), "life scales with level")
	check(is_equal_approx(Rules.mitigation({"armor": 600.0}, "physical", 1), 600.0 / 1210.0), "armor mitigation formula")
	check(is_equal_approx(Rules.mitigation({"armor": 0.0, "resistance": 600.0}, "magic", 1), 600.0 / 1210.0), "magic uses resistance")
	check(Rules.mitigation({"armor": 1e9}, "physical", 1) == Rules.MAX_MITIGATION, "mitigation is capped")
	var trojan := class_stats("Trojan")
	check(Rules.resolve(trojan, {"armor": 0.0}, rng)["hits"].size() == 2, "Trojans strike twice per swing")
	var always_crit := {"damage": [10.0, 10.0], "crit": 5.0, "hits": 1, "level": 1, "type": "physical"}
	var critical := [Critical.new()]
	var crit_count := 0
	for _attempt in 400:
		if Rules.resolve(always_crit, {}, rng, critical)["hits"][0]["crit"]:
			crit_count += 1
	check(crit_count > 240 and crit_count < 360, "critical chance is capped at 75%% (got %d/400)" % crit_count)
	var crit_hit: Array = Rules.resolve(always_crit, {}, rng, critical)["hits"]
	check(crit_hit[0]["amount"] in [10, 15], "a critical hit deals 1.5 times the damage")
	var plain := 0
	for _attempt in 100:
		if Rules.resolve(always_crit, {}, rng)["hits"][0]["crit"]:
			plain += 1
	check(plain == 0, "without combat-critical no hit is critical")
	var dodges := 0
	for _attempt in 400:
		if Rules.resolve(always_crit, {"dodge": 9.0}, rng, critical)["hits"][0]["dodged"]:
			dodges += 1
	check(dodges > 150 and dodges < 250, "dodge is capped at 50%% (got %d/400)" % dodges)
	var feeble := {"damage": [0.1, 0.1], "crit": 0.0, "hits": 1, "level": 1}
	check(Rules.resolve(feeble, {"armor": 1e9}, rng)["amount"] == 1, "a hit that lands deals at least 1")
	check(Rules.monster_kind({"damage": "lots"}).is_empty() and Rules.monster_kind(5).is_empty(), "bad monster definitions are refused")
	check(Rules.monster_kind({"damage": [1, 2], "speed": 1e12})["speed"] == 50.0, "monster settings are clamped")


## The shipped defaults: the walled city is the safe zone (the player spawns at 0, 4 inside it),
## and the monsters live in the fields outside the walls, within the city's own 500 m map, where
## neither their leash nor their roaming can bring them back to the wall.
func check_training_yard(config: Dictionary) -> void:
	var world := FakeWorld.new()
	var combat := start_module(world, FakeRealtime.new(), config)
	check(combat.in_safe_zone(Vector3(0, 0.1, 4)), "the player spawn is safe")
	check(combat.mobs.size() >= 2, "the fields have monsters")
	for mob in combat.mobs:
		var home: Vector3 = mob["home"]
		var reach := float(mob["kind"]["leash"]) + maxf(float(mob.get("roam", 0.0)), 0.0)
		check(absf(home.x) <= 250.0 and absf(home.z) <= 250.0, "monster %d lives on the city's map" % mob["id"])
		check(maxf(absf(home.x), absf(home.z)) - reach > combat.safe_half_extent, "monster %d cannot be drawn to the wall" % mob["id"])
	combat.module_stop({})


## Starts the parent with `config`, then the parts named in `with_parts` in that order, the way
## the module host does. Settings in `config` that belong to a part's manifest go to that part
## instead of the parent. The started parts are kept in `parts`.
func start_module(world: FakeWorld, realtime: FakeRealtime, config: Dictionary, with_parts: Array = ALL_PARTS,
		documents: Variant = null, seed_value: int = 11) -> Combat:
	var services := FakeServices.new()
	services.services = {"core.realtime": realtime, "world.players": world}
	var parent_config := config.duplicate(true)
	var part_configs := {}
	for part_name in PART_SCRIPTS:
		var part_manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/combat/%s/manifest.json" % part_name))
		var part_config: Dictionary = part_manifest["config"]["defaults"].duplicate(true)
		for key in part_manifest["config"]["schema"]:
			if parent_config.has(key):
				part_config[key] = parent_config[key]
				parent_config.erase(key)
		part_configs[part_name] = part_config
	var combat := Combat.new()
	combat.rng.seed = seed_value
	var context := {"id": "combat", "services": services, "config": parent_config}
	if documents != null:
		context["documents"] = documents
	var result: Variant = combat.module_start(context)
	check(typeof(result) == TYPE_BOOL and result, "combat starts: %s" % str(result))
	parts = {}
	for part_name in with_parts:
		var part: Object = PART_SCRIPTS[part_name].new()
		var started: Variant = part.module_start({"id": "combat-" + part_name, "services": services, "config": part_configs[part_name]})
		check(typeof(started) == TYPE_BOOL and started, "combat-%s starts: %s" % [part_name, str(started)])
		parts[part_name] = part
	return combat


func test_module() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/combat/manifest.json"))
	var shipped: Dictionary = manifest["config"]["defaults"]
	check_training_yard(shipped)
	# The checks below use a fixed wilderness layout so they hold whatever the shipped
	# defaults are: a 400 m safe city, a raider camp and a hound pack north of it.
	var defaults: Dictionary = shipped.duplicate(true)
	defaults["safe_center"] = [0.0, 0.0]
	defaults["safe_half_extent"] = 200.0
	defaults["monsters"]["scrap_raider"].merge({"aggro": 14.0, "leash": 40.0, "respawn": 20.0}, true)
	defaults["monsters"]["rust_hound"].merge({"aggro": 18.0, "leash": 45.0, "respawn": 15.0}, true)
	defaults["spawns"] = [
		{"kind": "scrap_raider", "p": [0.0, 0.1, -240.0], "count": 4, "radius": 12.0},
		{"kind": "rust_hound", "p": [40.0, 0.1, -265.0], "count": 3, "radius": 8.0}]
	var world := FakeWorld.new()
	var realtime := FakeRealtime.new()

	# Missing services and broken settings stop the module with a reason.
	var bare := FakeServices.new()
	check(typeof(Combat.new().module_start({"id": "combat", "services": bare, "config": defaults})) == TYPE_STRING, "needs world.players")
	var broken: Dictionary = defaults.duplicate(true)
	broken["spawns"] = [{"kind": "dragon", "p": [0, 0, 0]}]
	var services := FakeServices.new()
	services.services = {"core.realtime": FakeRealtime.new(), "world.players": world}
	check(typeof(Combat.new().module_start({"id": "combat", "services": services, "config": broken})) == TYPE_STRING, "unknown spawn kinds are refused")

	var combat := start_module(world, realtime, defaults)
	check(combat.mobs.size() == 7, "default spawns place 7 monsters")
	check(realtime.channels.has("combat"), "claims the combat channel")

	# Joining needs the world first; the class picks the stat block.
	check(combat.realtime_join(1, "ann", {"op": "join"}) is String, "cannot join combat before the world")
	world.places[1] = Vector3(0, 0.1, 4)
	world.classes[1] = "Sorcerer"
	check(combat.realtime_join(1, "ann", {"op": "hello"}) is String, "the first message must be join")
	check(combat.realtime_join(1, "ann", {"op": "join"}) == true, "joins after the world")
	var ready: Array = realtime.ops(1, "ready")
	check(ready.size() == 1 and ready[0]["msg"]["class"] == "Sorcerer" and ready[0]["msg"]["range"] == 18.0, "ready carries the class block")

	# A raider at its home; the mage stands in the safe zone, then steps out.
	var raider: Dictionary = combat.mobs[0]
	var home: Vector3 = raider["home"]
	check(not combat.in_safe_zone(home), "monsters live outside the safe zone")
	world.places[1] = Vector3(0, 0.1, -150)
	check(combat.attack(1, raider["id"], 1000) == "safe", "no attacks from inside the safe zone")
	world.places[1] = home + Vector3(0, 0, 30)
	check(combat.attack(1, raider["id"], 1000) == "range", "out of range is refused")
	for bad in ["1", [1], null, 1e9, -3, {"id": 1}]:
		check(combat.attack(1, bad, 1000) == "target", "bad target refused: %s" % str(bad))
	# Fists (1.2 m): the slack is at most half the reach, so 2 m away is too far.
	var kept_range: float = combat.fighters[1]["stats"]["range"]
	combat.fighters[1]["stats"]["range"] = 1.2
	world.places[1] = home + Vector3(0, 0, 2.0)
	check(combat.attack(1, raider["id"], 1000) == "range", "bare fists do not reach 2 m")
	world.places[1] = home + Vector3(0, 0, 1.5)
	check(combat.attack(1, raider["id"], 1000) != "range", "bare fists reach 1.5 m")
	combat.fighters[1]["stats"]["range"] = kept_range
	combat.fighters[1]["swing_ms"] = 0
	world.places[1] = home + Vector3(0, 0, 18)
	var life: float = raider["hp"]
	check(combat.attack(1, raider["id"], 1000) == "", "an attack in range lands")
	check(raider["hp"] < life or realtime.ops(1, "hit").back()["msg"]["dodged"], "the raider took damage or dodged")
	check(raider["target"] == 1, "a monster that is hit chases its attacker")
	check(combat.attack(1, raider["id"], 1200) == "cooldown", "attacks faster than the swing interval are refused")
	check(combat.attack(1, raider["id"], 1000 + 1600 - 50) == "", "network jitter within the grace is accepted")

	# The raider closes in and hits back; it does not walk faster than its speed.
	var before: Vector3 = raider["p"]
	combat.step(0.1, 3000)
	check(absf(combat._flat(before, raider["p"]) - 0.45) < 0.01, "monsters move at their speed")
	var hp_before: float = combat.fighters[1]["hp"]
	var now := 3000
	for _tick in 80:
		now += 100
		combat.step(0.1, now)
	check(combat._flat(raider["p"], world.places[1]) <= raider["kind"]["range"] + 0.01, "the raider reached the mage")
	check(combat.fighters[1]["hp"] < hp_before, "the raider hurt the mage")
	check(realtime.ops(1, "hit").any(func(entry): return entry["msg"]["src"] == "m%d" % raider["id"] and entry["msg"]["dst"] == "p1"), "monster hits are announced")

	# Kill the raider: it dies, is announced, and returns at home after its respawn time.
	var swings := 0
	while raider["dead_ms"] == 0 and swings < 50:
		now += 1700
		combat.fighters[1]["hp"] = 150.0
		check(combat.attack(1, raider["id"], now) == "", "swing %d lands" % swings)
		swings += 1
	check(raider["dead_ms"] != 0, "the raider died")
	check(realtime.ops(1, "die").any(func(entry): return entry["msg"]["who"] == "m%d" % raider["id"]), "monster death is announced")
	check(combat.attack(1, raider["id"], now + 2000) == "target", "dead monsters cannot be attacked")
	check(not combat.snapshot_for(1)["mobs"].any(func(row): return row["id"] == raider["id"]), "dead monsters are not shown")
	combat.step(0.1, now + 19000)
	check(raider["dead_ms"] != 0, "not back before its respawn time")
	combat.step(0.1, now + 20100)
	check(raider["dead_ms"] == 0 and raider["hp"] == raider["kind"]["life"] and raider["p"] == home, "the raider respawns at home at full life")

	# Leash: a monster pulled too far from home gives up and walks home, healing on arrival.
	now += 30000
	var hound: Dictionary = combat.mobs[4]
	world.places[1] = hound["home"] + Vector3(0, 0, 10)
	combat.attack(1, hound["id"], now)
	check(hound["target"] == 1, "the hound chases")
	world.places[1] = hound["home"] + Vector3(0, 0, 400)
	for _tick in 200:
		now += 100
		combat.step(0.1, now)
	check(hound["target"] != 1, "the hound gave up beyond its leash")
	for _tick in 300:
		now += 100
		combat.step(0.1, now)
	check(hound["p"] == hound["home"] or combat._flat(hound["p"], hound["home"]) < 0.5, "the hound walked home")
	check(hound["hp"] == hound["kind"]["life"], "the hound heals at home")

	# Safe zone: monsters drop players who reach it.
	world.places[1] = hound["home"] + Vector3(0, 0, 5)
	combat.attack(1, hound["id"], now + 5000)
	world.places[1] = Vector3(0, 0.1, -190)
	now += 5100
	combat.step(0.1, now)
	check(hound["target"] == -1, "monsters give up on players in the safe zone")

	# Death and respawn.
	for mob in combat.mobs:
		mob["target"] = -1
		mob["returning"] = false
		mob["p"] = mob["home"]
	var raider2: Dictionary = combat.mobs[1]
	world.places[1] = raider2["home"] + Vector3(0.5, 0, 0)
	combat.fighters[1]["hp"] = 1.0
	for _tick in 50:
		now += 100
		combat.step(0.1, now)
		if combat.fighters[1]["dead_ms"] != 0:
			break
	check(combat.fighters[1]["dead_ms"] != 0, "the mage died")
	check(realtime.ops(1, "die").any(func(entry): return entry["msg"]["who"] == "p1"), "player death is announced")
	check(combat.attack(1, raider2["id"], now + 3000) == "dead", "the dead cannot attack")
	combat.step(0.1, now + 100)
	check(raider2["target"] != 1, "monsters ignore the dead")
	check(not combat.respawn(1, now + 1000), "no respawn before respawn_seconds")
	check(combat.respawn(1, now + 5100), "respawn after respawn_seconds")
	check(combat.fighters[1]["hp"] == combat.fighters[1]["stats"]["life"] and world.homes_sent == [1], "respawn restores life and sends home")
	check(realtime.ops(1, "respawned").size() == 1, "respawn is confirmed")

	# Regeneration after the delay without damage.
	now += 10000
	combat.fighters[1]["hp"] = 50.0
	combat.fighters[1]["hurt_ms"] = now
	combat.step(1.0, now + 1000)
	check(combat.fighters[1]["hp"] == 50.0, "no regeneration right after damage")
	combat.step(1.0, now + 7000)
	check(is_equal_approx(combat.fighters[1]["hp"], 50.0 + 150.0 * 0.04), "regenerates 4%% of life per second after the delay")

	# Snapshot: nearest first, small enough for one UDP packet, other players listed.
	world.places[1] = raider2["home"] + Vector3(0, 0, 6)
	world.places[2] = world.places[1] + Vector3(3, 0, 0)
	world.classes[2] = "Trojan"
	combat.realtime_join(2, "bob", {"op": "join"})
	var snap: Dictionary = combat.snapshot_for(1)
	check(snap["me"]["max"] == 150 and not snap["me"]["dead"], "snapshot carries own life")
	check(snap["players"].size() == 1 and snap["players"][0]["id"] == 2, "snapshot lists nearby players")
	check(snap["mobs"].size() > 0, "snapshot lists nearby monsters")
	var distances: Array = snap["mobs"].map(func(row): return combat._flat(world.places[1], Vector3(row["p"][0], row["p"][1], row["p"][2])))
	var sorted := distances.duplicate()
	sorted.sort()
	check(distances == sorted, "monsters nearest first")
	check(JSON.stringify(snap).length() < 1024, "snapshot fits one packet (%d bytes)" % JSON.stringify(snap).length())

	# Leaving the world or the channel forgets the fighter and frees its monsters.
	raider2["target"] = 2
	world.places.erase(2)
	combat.step(0.1, now + 8000)
	check(not combat.fighters.has(2) and raider2["target"] != 2, "players who left the world leave combat")
	combat.realtime_leave(1, "ann")
	check(combat.fighters.is_empty(), "leaving forgets the fighter")
	combat.module_stop({})
	check(not realtime.channels.has("combat"), "stopping releases the channel")


func test_progression() -> void:
	# The curve: placeholder costs to 69, 6% growth after, nothing at the cap.
	check(Progress.xp_to_next(1, 100.0, 1.5) == 100 and Progress.xp_to_next(4, 100.0, 1.5) == 800, "early costs follow base * level ^ exponent")
	var cost69 := Progress.xp_to_next(69, 100.0, 1.5)
	check(Progress.xp_to_next(70, 100.0, 1.5) == int(round(100.0 * pow(69.0, 1.5) * 1.06)), "level 70 costs 6% more than level 69")
	check(Progress.xp_to_next(139, 100.0, 1.5) > cost69 * 50 and Progress.xp_to_next(140, 100.0, 1.5) == 0, "late levels grow; the cap has no next level")
	# Rewards: 20% of a level at level 1, tier multipliers, falloff on weak monsters, none at the cap.
	check(is_equal_approx(Progress.kill_xp(1, 1, "regular", 1.0, 100.0, 1.5), 20.0), "a level-1 kill is 20% of the next level")
	check(is_equal_approx(Progress.kill_xp(1, 1, "boss", 1.0, 100.0, 1.5), 40.0), "bosses give twice as much")
	check(is_equal_approx(Progress.kill_xp(140, 140, "world", 1.0, 100.0, 1.5), 0.0), "no XP at the cap")
	var fair := Progress.kill_xp(20, 20, "regular", 1.0, 100.0, 1.5)
	check(is_equal_approx(Progress.kill_xp(20, 13, "regular", 1.0, 100.0, 1.5), fair * 0.8), "monsters 7 levels below give 20% less")
	check(is_equal_approx(Progress.kill_xp(60, 1, "regular", 1.0, 100.0, 1.5), Progress.kill_xp(60, 60, "regular", 1.0, 100.0, 1.5) * 0.1), "falloff stops at 10%")
	check(Rules.monster_kind({"damage": [1, 2], "tier": "dragon"})["tier"] == "regular", "unknown tiers are regular")
	# Adding XP: overflow crosses several levels; the cap discards the rest.
	check(Progress.add_xp(1, 0, 99, 100.0, 1.5) == {"level": 1, "xp": 99}, "below the cost stays at the level")
	check(Progress.add_xp(1, 50, 100 + 283 + 10 - 50, 100.0, 1.5) == {"level": 3, "xp": 10}, "overflow advances several levels")
	check(Progress.add_xp(139, 0, 1 << 40, 100.0, 1.5) == {"level": 140, "xp": 0}, "XP beyond the cap is discarded")

	# The module: two players share a kill by damage, level up, and their progress is saved.
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/combat/manifest.json"))
	var config: Dictionary = manifest["config"]["defaults"].duplicate(true)
	config["safe_half_extent"] = 1.0
	config["kill_xp_share"] = 10.0  # two level-1 costs per kill, so one shared kill can level a player
	config["spawns"] = [{"kind": "scrap_raider", "p": [0.0, 0.1, -50.0], "count": 1, "radius": 0.0}]
	var world := FakeWorld.new()
	var realtime := FakeRealtime.new()
	var documents := FakeDocuments.new()
	documents.docs["p_char102"] = {"level": 3, "xp": 7}
	var combat := start_module(world, realtime, config, ALL_PARTS, documents, 5)
	world.places[1] = Vector3(0, 0.1, -48)
	world.places[2] = Vector3(1, 0.1, -48)
	world.classes[1] = "Warrior"
	world.classes[2] = "Warrior"
	combat.realtime_join(1, "ann", {"op": "join"})
	combat.realtime_join(2, "bob", {"op": "join"})
	check(combat.fighters[1]["level"] == 1 and combat.fighters[2]["level"] == 3 and combat.fighters[2]["xp"] == 7, "saved progress is loaded")
	check(realtime.ops(2, "ready")[0]["msg"]["level"] == 3 and realtime.ops(2, "ready")[0]["msg"]["next"] == Progress.xp_to_next(3, 100.0, 1.5), "ready carries level and the next cost")
	check(combat.fighters[2]["stats"]["life"] == class_stats("Warrior", 3)["life"], "stats follow the saved level")
	check(combat.snapshot_for(1)["players"][0]["lvl"] == 3 and combat.snapshot_for(1)["me"]["lvl"] == 1, "snapshots carry levels")

	var raider: Dictionary = combat.mobs[0]
	var now := 1000
	var turn := 0
	while raider["dead_ms"] == 0 and now < 200000:
		var attacker := 1 if turn % 3 != 2 else 2  # ann deals about two thirds of the damage
		combat.fighters[attacker]["swing_ms"] = 0
		combat.fighters[1]["hp"] = 260.0
		combat.fighters[2]["hp"] = 400.0
		combat.attack(attacker, raider["id"], now)
		now += 2000
		turn += 1
	check(raider["dead_ms"] != 0, "the shared raider died")
	var ann_gain: Array = realtime.ops(1, "xp")
	var bob_gain: Array = realtime.ops(2, "xp")
	check(ann_gain.size() == 1 and bob_gain.size() == 1, "both attackers earn XP")
	var ann_full := Progress.kill_xp(1, 1, "regular", 10.0, 100.0, 1.5)
	var bob_full := Progress.kill_xp(3, 1, "regular", 10.0, 100.0, 1.5)
	check(ann_gain[0]["msg"]["gain"] / ann_full > 1.2 * bob_gain[0]["msg"]["gain"] / bob_full, "the bigger share of damage earns more")
	check(absf(ann_gain[0]["msg"]["gain"] / ann_full + bob_gain[0]["msg"]["gain"] / bob_full - 1.0) < 0.02, "the shares add up to one kill")
	check(combat.fighters[1]["level"] == 2 and realtime.ops(1, "level").size() == 1, "ann levels up and it is announced")
	check(realtime.ops(2, "level").any(func(entry): return entry["msg"]["who"] == "p1"), "players nearby see the level-up")
	check(combat.fighters[1]["stats"]["life"] == class_stats("Warrior", 2)["life"] and combat.fighters[1]["hp"] == float(combat.fighters[1]["stats"]["life"]), "a level-up rescales stats and refills life")
	check(raider["hurt_by"].is_empty(), "credit is cleared after the reward")

	# Saving: while changed, at most every save_seconds; never for nothing; failures retry.
	var writes := documents.writes
	now += 30000
	combat.step(0.1, now)
	check(documents.writes == writes + 2 and documents.docs["p_char101"]["level"] == 2, "changed progress is saved")
	combat.step(0.1, now + 25000)
	check(documents.writes == writes + 2, "unchanged progress is not written again")
	parts["progression"].grant_xp(2, 3)
	documents.fail = true
	combat.step(0.1, now + 25000)
	check(combat.fighters[2]["dirty"], "a failed save stays pending")
	documents.fail = false
	combat.step(0.1, now + 50000)
	check(not combat.fighters[2]["dirty"] and documents.docs["p_char102"]["xp"] == combat.fighters[2]["xp"], "the next save succeeds")
	parts["progression"].grant_xp(1, 5)
	combat.realtime_leave(1, "ann")
	check(not combat.fighters.has(1) and documents.docs["p_char101"]["xp"] == ann_gain[0]["msg"]["xp"] + 5, "leaving saves")

	# The same character rejoining under a new peer id before the old one is dropped keeps
	# the newest progress instead of an older save.
	parts["progression"].grant_xp(2, 4)
	var bob_xp: int = combat.fighters[2]["xp"]
	world.places[9] = world.places[2]
	world.classes[9] = "Warrior"
	world.keys[9] = "p_char102"
	combat.realtime_join(9, "bob", {"op": "join"})
	check(not combat.fighters.has(2) and combat.fighters[9]["level"] == 3 and combat.fighters[9]["xp"] == bob_xp, "a rejoin takes over the live progress")
	parts["progression"].grant_xp(9, 2)
	combat.module_stop({})
	check(documents.docs["p_char102"]["xp"] == bob_xp + 2, "stopping saves unsaved progress")


func test_carrion() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/combat/manifest.json"))
	var cfg: Dictionary = manifest.config.defaults
	cfg.spawns = [{"kind":"rust_hound", "alternate":"carrion", "chance":1.0, "p":[0,0,-10]}]
	cfg.safe_half_extent = 4.0  # a small yard, so the carrion and the player are both outside it
	var world := FakeWorld.new()
	var rt := FakeRealtime.new()
	var combat := start_module(world, rt, cfg)
	world.places[1] = Vector3(0,0,-7)
	combat.realtime_join(1, "test", {"op":"join"})
	var mob: Dictionary = combat.mobs[0]
	check(mob.k == "carrion" and mob.hp == 115, "alternate spawn has correct life")
	combat.step(0.05, 1000)
	check(combat.snapshot_for(1).mobs[0].clip == "Pounce", "pounce announced")
	combat.step(0.05, 1650)
	check(mob.p.z > -10 and mob.p.z < -8.1 and rt.ops(1, "hit").is_empty(), "leap before contact")
	world.places[1] = Vector3(4,0,-7)
	combat.step(0.05, 1960)
	check(rt.ops(1, "hit").is_empty(), "player can dodge landing")
	combat.step(0.05, 2400)
	world.places[1] = Vector3(0,0,-7)
	combat.step(0.05, 2600)
	check(mob.motion.clip in ["Bite", "Claw Swipe"], "melee windup")
	combat.step(0.05, 3180)
	combat.step(0.05, 3200)
	check(rt.ops(1, "hit").size() == 1, "one hit per strike")
	mob.dead_ms = 3250
	mob.chance = 0.0
	combat.step(0.05, 16000)
	check(mob.k == "rust_hound" and mob.hp == 90 and mob.motion.is_empty(), "respawn rerolls species")
	combat.module_stop({})


## A wilderness layout with one raider far from a small safe zone, for the parts tests.
func parts_config() -> Dictionary:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/combat/manifest.json"))
	var config: Dictionary = manifest["config"]["defaults"].duplicate(true)
	config["safe_center"] = [0.0, 0.0]
	config["safe_half_extent"] = 1.0
	config["base_swing_seconds"] = 3.0
	config["spawns"] = [{"kind": "scrap_raider", "p": [0.0, 0.1, -50.0], "count": 1, "radius": 0.0}]
	return config


## Swings at the raider until it dies (life kept topped up), starting at `now`. Returns the time after.
func kill_raider(combat: Combat, peer_id: int, now: int) -> int:
	var raider: Dictionary = combat.mobs[0]
	var swings := 0
	while raider["dead_ms"] == 0 and swings < 200:
		combat.fighters[peer_id]["swing_ms"] = 0
		combat.fighters[peer_id]["hp"] = 10000.0
		combat.attack(peer_id, raider["id"], now)
		now += 4000
		swings += 1
	check(raider["dead_ms"] != 0, "the raider died")
	return now


func join(world: FakeWorld, combat: Combat, peer_id: int, class_id: String) -> void:
	world.places[peer_id] = Vector3(0, 0.1, -48)
	world.classes[peer_id] = class_id
	check(combat.realtime_join(peer_id, "p%d" % peer_id, {"op": "join"}) == true, "player %d joins" % peer_id)


func test_parts() -> void:
	# The parent alone: one fallback fighter block, the base swing interval with no grace,
	# no critical hits, no XP, everyone level 1, and the same message shapes.
	var world := FakeWorld.new()
	var realtime := FakeRealtime.new()
	var documents := FakeDocuments.new()
	var combat := start_module(world, realtime, parts_config(), [], documents)
	check(combat.parts.is_empty(), "no parts are plugged in")
	join(world, combat, 1, "Sorcerer")
	var ready: Dictionary = realtime.ops(1, "ready")[0]["msg"]
	check(ready["class"] == "Fighter" and ready["life"] == 260 and ready["range"] == 2.5, "without classes every player is a Fighter")
	check(ready["level"] == 1 and ready["xp"] == 0 and ready["next"] == 0 and ready["interval"] == 3.0, "ready keeps its shape: level 1, no XP, base interval")
	var raider: Dictionary = combat.mobs[0]
	check(combat.attack(1, raider["id"], 1000) == "", "the parent alone resolves attacks")
	check(combat.attack(1, raider["id"], 1000 + 3000 - 50) == "cooldown", "without attack-speed there is no grace")
	check(combat.attack(1, raider["id"], 1000 + 3000) == "", "the base interval paces swings")
	combat.fighters[1]["stats"]["crit"] = 1.0
	var now := kill_raider(combat, 1, 8000)
	check(not realtime.ops(1, "hit").any(func(entry): return entry["msg"]["crit"]), "without critical no hit is critical")
	check(realtime.ops(1, "xp").is_empty() and combat.fighters[1]["level"] == 1, "without progression a kill gives no XP")
	combat.realtime_leave(1, "p1")
	combat.module_stop({})
	check(documents.writes == 0, "without progression nothing is saved")

	# combat-classes alone: the chosen class, but the parent still paces swings.
	world = FakeWorld.new()
	realtime = FakeRealtime.new()
	combat = start_module(world, realtime, parts_config(), ["classes"])
	join(world, combat, 1, "Sorcerer")
	ready = realtime.ops(1, "ready")[0]["msg"]
	check(ready["class"] == "Sorcerer" and ready["range"] == 18.0 and ready["life"] == 150, "classes alone gives the class block")
	check(ready["interval"] == 3.0, "without attack-speed the Sorcerer swings at the base interval")
	combat.module_stop({})

	# combat-attack-speed alone: the stat block's interval and the 100 ms grace.
	world = FakeWorld.new()
	realtime = FakeRealtime.new()
	combat = start_module(world, realtime, parts_config(), ["attack-speed"])
	join(world, combat, 1, "Sorcerer")
	check(realtime.ops(1, "ready")[0]["msg"]["interval"] == 1.2, "attack-speed reads the fallback block's interval")
	raider = combat.mobs[0]
	check(combat.attack(1, raider["id"], 1000) == "", "first swing lands")
	check(combat.attack(1, raider["id"], 1000 + 1200 - 150) == "cooldown", "too early is refused")
	check(combat.attack(1, raider["id"], 1000 + 1200 - 50) == "", "within the grace is accepted")
	combat.module_stop({})

	# combat-critical alone: a fighter whose block says crit 1.0 is capped at 75% critical.
	world = FakeWorld.new()
	realtime = FakeRealtime.new()
	combat = start_module(world, realtime, parts_config(), ["critical"])
	join(world, combat, 1, "Sorcerer")
	combat.mobs[0]["kind"]["life"] = 1000000
	combat.mobs[0]["hp"] = 1000000.0
	combat.fighters[1]["stats"]["crit"] = 1.0
	for swing in 200:
		combat.fighters[1]["swing_ms"] = 0
		combat.attack(1, combat.mobs[0]["id"], 1000 + swing)
	var crits: int = realtime.ops(1, "hit").filter(func(entry): return entry["msg"]["src"] == "p1" and entry["msg"]["crit"]).size()
	check(crits > 110 and crits < 190, "critical alone caps the chance at 75%% (got %d/200)" % crits)
	combat.module_stop({})

	# combat-progression with classes missing: the Fighter earns XP, levels up and is saved.
	world = FakeWorld.new()
	realtime = FakeRealtime.new()
	documents = FakeDocuments.new()
	var config := parts_config()
	config["kill_xp_share"] = 10.0
	combat = start_module(world, realtime, config, ["progression"], documents)
	join(world, combat, 1, "Sorcerer")
	check(realtime.ops(1, "ready")[0]["msg"]["next"] == 100, "progression adds the next-level cost to ready")
	now = kill_raider(combat, 1, 1000)
	check(realtime.ops(1, "xp").size() == 1 and combat.fighters[1]["level"] == 2, "a kill levels the Fighter up")
	check(combat.fighters[1]["class"] == "Fighter" and combat.fighters[1]["stats"]["life"] == int(round(260 * 1.004)), "the fallback block is rescaled")
	combat.realtime_leave(1, "p1")
	check(documents.docs["p_char101"]["level"] == 2, "leaving saves in the parent's store")
	combat.module_stop({})

	# Switching a part off while combat runs: the parent's default takes over at once.
	world = FakeWorld.new()
	realtime = FakeRealtime.new()
	documents = FakeDocuments.new()
	combat = start_module(world, realtime, config, ALL_PARTS, documents)
	join(world, combat, 1, "Trojan")
	parts["critical"].module_stop({})
	parts["attack-speed"].module_stop({})
	check(not combat.parts.has("combat-critical") and combat.swing_seconds(combat.fighters[1]) == 3.0, "removed parts unplug from the parent")
	combat.fighters[1]["stats"]["crit"] = 1.0
	realtime.sent.clear()
	now = kill_raider(combat, 1, 1000)
	check(not realtime.ops(1, "hit").any(func(entry): return entry["msg"]["crit"]), "no critical hits once critical is off")
	parts["progression"].grant_xp(1, 3)
	parts["progression"].module_stop({})
	check(documents.docs["p_char101"]["xp"] == combat.fighters[1]["xp"], "switching progression off saves first")
	var xp_messages: int = realtime.ops(1, "xp").size()
	combat.mobs[0]["dead_ms"] = 0
	combat.mobs[0]["hp"] = float(combat.mobs[0]["kind"]["life"])
	kill_raider(combat, 1, now)
	check(realtime.ops(1, "xp").size() == xp_messages, "no XP once progression is off")
	parts["critical"].module_start({"id": "combat-critical", "services": _services_of(combat, world, realtime), "config": {}})
	check(combat.parts.has("combat-critical"), "a part can be switched back on")
	combat.module_stop({})
	parts = {}


## A services stand-in that already offers the running parent, for restarting a part.
func _services_of(combat: Combat, world: FakeWorld, realtime: FakeRealtime) -> FakeServices:
	var services := FakeServices.new()
	services.services = {"core.realtime": realtime, "world.players": world, "combat.core": combat}
	return services


## One swing of `attacker` against `defender` through the given modifier parts (and an optional
## mitigation part); returns the first hit's amount.
func one_hit(attacker: Dictionary, defender: Dictionary, modifiers: Array, seed_value: int = 3, mitigator: Object = null) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return int(Rules.resolve(attacker, defender, rng, modifiers, mitigator)["hits"][0]["amount"])


## Counts, over `count` swings, the hits for which `predicate` is true.
func count_hits(attacker: Dictionary, defender: Dictionary, modifiers: Array, count: int, seed_value: int, predicate: Callable) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var matched := 0
	for _i in count:
		if predicate.call(Rules.resolve(attacker, defender, rng, modifiers)["hits"][0]):
			matched += 1
	return matched


## Attributes, damage rules, layered defense, and the crit_damage row.
func test_stat_parts() -> void:
	# Attributes: ten of each, plus the class profile once per ten levels, plus bonus points.
	var warrior: Dictionary = Attributes.attributes_of("Warrior", 1)
	check(warrior == {"strength": 18.0, "intelligence": 10.0, "willpower": 14.0, "dexterity": 10.0}, "Warrior level 1 attributes")
	check(Attributes.attributes_of("Warrior", 10)["strength"] == 18.0 and Attributes.attributes_of("Warrior", 11)["strength"] == 26.0, "the profile adds one stage every ten levels")
	check(Attributes.attributes_of("Nobody", 1) == warrior and Attributes.attributes_of("Fighter", 1) == warrior, "unknown classes use the Warrior profile")
	var bonus: Dictionary = Attributes.attributes_of("Sorcerer", 1, {"strength": 10, "bogus": 5, "intelligence": "x", "willpower": INF})
	check(bonus == {"strength": 20.0, "intelligence": 18.0, "willpower": 14.0, "dexterity": 10.0}, "bonus points add; unknown names, text and infinity are ignored")
	check(Attributes.attributes_of("Sorcerer", 1, {"strength": 1e12})["strength"] == Attributes.MAX_POINTS, "attributes are capped")

	# Attributes plugged into the parent: the original numbers.
	var world := FakeWorld.new()
	var realtime := FakeRealtime.new()
	var combat := start_module(world, realtime, parts_config(), ["classes", "attributes"])
	join(world, combat, 1, "Warrior")
	var stats: Dictionary = combat.fighters[1]["stats"]
	check(stats["life"] == 270, "Warrior life is 260 plus 4%")
	check(is_equal_approx(stats["armor"], (220.0 + 18.0 * 4.0) * 1.14), "Strength adds 4 armor a point, then the class's 14%")
	check(is_equal_approx(stats["damage"][0], 22.0 * 1.18) and is_equal_approx(stats["damage"][1], 30.0 * 1.18), "the primary attribute adds 1% damage a point")
	check(is_equal_approx(stats["crit"], 0.07) and is_equal_approx(stats["dodge"], 0.045), "Dexterity adds 0.2% crit and 0.15% dodge a point")
	check(is_equal_approx(stats["regen"], 22.8) and is_equal_approx(stats["heal"], 1.14), "Willpower adds 0.2 energy a second and 1% healing a point")
	check(is_equal_approx(stats["overpower"], 0.03) and is_equal_approx(stats["overpower_power"], 1.28), "overpower is 3% with 2% power per Willpower")
	check(stats["resist_rating"].size() == Rules.DAMAGE_TYPES.size() and is_equal_approx(stats["resist_rating"]["fire"], 40.0), "Intelligence adds 4 resistance rating a point, to every type")
	combat.fighters[1]["bonus_attributes"] = {"strength": 100}
	combat.set_level(1, 1)
	check(is_equal_approx(combat.fighters[1]["stats"]["armor"], (220.0 + 118.0 * 4.0) * 1.14), "gear or buff points count when stats are rebuilt")
	combat.module_stop({})
	combat = start_module(world, realtime, parts_config(), ["classes", "attributes"])
	join(world, combat, 2, "Sorcerer")
	stats = combat.fighters[2]["stats"]
	check(stats["life"] == 150 and is_equal_approx(stats["armor"], 100.0) and is_equal_approx(stats["damage"][0], 26.0 * 1.18 * 1.06), "Sorcerer profile: no life or armor change, +6% damage, Intelligence primary")
	combat.module_stop({})
	combat = start_module(world, realtime, parts_config(), ["classes"])
	join(world, combat, 1, "Warrior")
	check(combat.fighters[1]["stats"]["armor"] == 220.0 and not combat.fighters[1]["stats"].has("resist_rating"), "without attributes stats are the class block alone")
	combat.module_stop({})
	combat = start_module(world, realtime, parts_config(), ["attributes"])
	join(world, combat, 1, "Sorcerer")
	check(is_equal_approx(combat.fighters[1]["stats"]["armor"], (220.0 + 72.0) * 1.14), "attributes work without classes (Fighter uses the Warrior profile)")
	combat.module_stop({})

	# Damage: vulnerable, realm power, overpower and the lucky roll.
	var rules_part := Damage.new()
	var fire := {"damage": [100.0, 100.0], "type": "fire", "hits": 1, "level": 1, "life": 1000}
	check(one_hit(fire, {}, []) == 100 and one_hit(fire, {}, [rules_part]) == 100, "base hit; the damage part changes nothing with no stats")
	check(one_hit(fire, {"vulnerable": 1.0}, [rules_part]) == 120, "vulnerable targets take 20% more")
	fire["vulnerable_multiplier"] = 1.5
	check(one_hit(fire, {"vulnerable": 1.0}, [rules_part]) == 150 and one_hit(fire, {}, [rules_part]) == 100, "gear raises the vulnerable multiplier; no vulnerable, no bonus")
	fire.erase("vulnerable_multiplier")
	fire["power"] = {"fire": 0.5, "cold": 2.0}
	check(one_hit(fire, {}, [rules_part]) == 150, "realm power raises hits of its own damage type")
	check(one_hit(fire, {"vulnerable": 1.0}, [rules_part]) == 180, "vulnerable and realm power multiply (1.5 x 1.2)")
	check(one_hit({"damage": [100.0, 100.0], "type": "physical", "hits": 1, "level": 1, "power": {"fire": 3.0}}, {}, [rules_part]) == 100, "realm power ignores other damage types")
	fire["power"] = {"fire": 99.0}
	check(one_hit(fire, {}, [rules_part]) == 400, "realm power is capped at +300%")
	fire["power"] = {}
	fire["overpower"] = 1.0
	check(one_hit(fire, {}, [rules_part]) == 140, "overpower adds 4% of maximum life")
	fire["overpower_power"] = 2.0
	check(one_hit(fire, {}, [rules_part]) == 180, "overpower power multiplies that bonus")
	fire["overpower_power"] = 1.0
	check(one_hit(fire, {"resistance": 600.0}, [rules_part]) == 71, "overpower damage is mitigated too (100 + 40, x 0.504)")
	fire["overpower"] = 0.5
	var overpowered := count_hits(fire, {}, [rules_part], 400, 9, func(landed): return landed["amount"] == 140)
	check(overpowered > 150 and overpowered < 250, "overpower follows its chance (got %d/400)" % overpowered)
	fire["overpower"] = 0.0
	var lucky_base := count_hits(fire, {}, [rules_part], 600, 21, func(landed): return landed["lucky"])
	check(lucky_base > 30 and lucky_base < 95, "a hit is lucky 10%% of the time (got %d/600)" % lucky_base)
	fire["lucky_hit_bonus"] = 1.0
	var lucky_boosted := count_hits(fire, {}, [rules_part], 600, 21, func(landed): return landed["lucky"])
	check(lucky_boosted > 90 and lucky_boosted < 160, "+100%% Lucky Hit makes it 20%% (got %d/600)" % lucky_boosted)
	check(count_hits(fire, {}, [], 50, 21, func(landed): return landed["lucky"]) == 0, "without the damage part nothing is lucky")

	# crit_damage: the critical part reads the row, clamped to 1..5.
	var critical := Critical.new()
	var striker := {"damage": [100.0, 100.0], "type": "physical", "hits": 1, "level": 1, "crit": 1.0, "crit_damage": 3.0}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var seen := {}
	for _i in 100:
		seen[int(Rules.resolve(striker, {}, rng, [critical])["hits"][0]["amount"])] = true
	check(seen.keys().all(func(amount): return amount == 100 or amount == 300) and seen.has(300), "crit_damage sets the critical multiplier")
	striker["crit_damage"] = 99.0
	rng.seed = 5
	var biggest := 0
	for _i in 100:
		biggest = maxi(biggest, int(Rules.resolve(striker, {}, rng, [critical])["hits"][0]["amount"]))
	check(biggest == 500, "crit_damage is capped at x5")
	striker.erase("crit_damage")
	rng.seed = 5
	biggest = 0
	for _i in 100:
		biggest = maxi(biggest, int(Rules.resolve(striker, {}, rng, [critical])["hits"][0]["amount"]))
	check(biggest == 150, "no crit_damage row means x1.5")

	# Defense: the original layered formula.
	var defense := Defense.new()
	check(is_equal_approx(Defense.blocked_share({"armor": 600.0}, "physical"), 600.0 / 1210.0), "armor reduction: armor / (armor + 600 + level x 10)")
	check(is_equal_approx(Defense.blocked_share({"armor": 600.0}, "fire"), 600.0 / 1210.0), "armor reduces every damage type")
	check(is_equal_approx(Defense.blocked_share({"armor": 600.0, "level": 11}, "fire"), 600.0 / 1310.0), "the defender's level counts")
	check(is_equal_approx(Defense.blocked_share({"resist_rating": {"fire": 500.0}}, "fire"), 500.0 / 1005.0), "resistance: rating / (rating + 500 + level x 5)")
	check(Defense.blocked_share({"resist_rating": {"fire": 500.0}}, "cold") == 0.0, "a rating only guards its own type")
	check(is_equal_approx(Defense.blocked_share({"resistance": 600.0}, "fire"), 600.0 / 1105.0) and Defense.blocked_share({"resistance": 600.0}, "physical") == 0.0, "the class block's flat resistance counts for every type except physical")
	var layered: float = 1.0 - (1.0 - 600.0 / 1210.0) * (1.0 - 500.0 / 1005.0)
	check(is_equal_approx(Defense.blocked_share({"armor": 600.0, "resist_rating": {"fire": 500.0}}, "fire"), layered), "armor and resistance layer multiplicatively")
	check(is_equal_approx(Defense.blocked_share({"armor": 1e9, "resist_rating": {"fire": 1e9}}, "fire"), 1.0 - 0.15 * 0.3), "armor caps at 85% and resistance at 70%")
	check(is_equal_approx(Defense.blocked_share({"damage_reduction": 0.5}, "fire"), 0.5) and is_equal_approx(Defense.blocked_share({"damage_reduction": 2.0}, "fire"), 0.75), "other damage reduction caps at 75%")
	check(Defense.blocked_share({"resist_rating": {"fire": -50.0}, "armor": -5.0}, "fire") == 0.0, "negative ratings do nothing")
	check(Defense.toughness({"life": 1000, "armor": 600.0}) == int(round(1000.0 / (1.0 - 600.0 / 1210.0))), "toughness is life over the share that gets through to the weakest type")
	var shot := {"damage": [100.0, 100.0], "type": "fire", "hits": 1, "level": 1}
	check(one_hit(shot, {"armor": 600.0}, []) == 100 and one_hit(shot, {"armor": 600.0}, [defense], 3, defense) == 50, "with the defense part armor stops fire damage too")
	check(one_hit(shot, {"resistance": 600.0}, [], 3, defense) == int(round(100.0 * (1.0 - 600.0 / 1105.0))), "the mitigation part replaces the parent's formula")
	check(Rules.mitigation({"armor": 600.0}, "physical", 1) == 600.0 / 1210.0, "the parent's own formula is unchanged")
	var blocked_count := count_hits({"damage": [100.0, 100.0], "type": "physical", "hits": 1, "level": 1}, {"block_chance": 1.0}, [defense], 400, 4, func(landed): return landed["amount"] == 65)
	check(blocked_count > 150 and blocked_count < 250, "block chance is capped at 50%% and cuts a hit by 35%% (got %d/400)" % blocked_count)
	check(one_hit(shot, {}, [defense], 3, defense) == 100, "no armor, rating or block means full damage")

	# Realm damage types.
	check(Rules.monster_kind({"damage": [1, 2], "type": "fire"})["type"] == "fire", "monsters may deal realm damage")
	check(Rules.monster_kind({"damage": [1, 2], "type": "banana"})["type"] == "physical", "unknown damage types become physical")
	check(Rules.monster_kind({"damage": [1, 2], "type": "magic"})["type"] == "magic", "magic is still a damage type")

	# Everything together runs, and parts plug in and out of the running parent.
	world = FakeWorld.new()
	realtime = FakeRealtime.new()
	combat = start_module(world, realtime, parts_config(), ["classes", "critical", "attack-speed", "attributes", "damage", "defense", "vitality", "shields"])
	join(world, combat, 1, "Warrior")
	var landed_hits := 0
	for attempt in 30:
		combat.fighters[1]["swing_ms"] = 0
		combat.attack(1, combat.mobs[0]["id"], 1000 + attempt * 5000)
	landed_hits = realtime.ops(1, "hit").filter(func(entry): return entry["msg"]["src"] == "p1" and not entry["msg"]["dodged"]).size()
	check(landed_hits > 0 and combat.mobs[0]["hp"] < combat.mobs[0]["kind"]["life"] or combat.mobs[0]["dead_ms"] != 0, "all the parts together resolve attacks")
	parts["defense"].module_stop({})
	check(not combat.parts.has("combat-defense") and combat.parts.has("combat-damage") and combat.mitigator() == null, "switching one part off leaves the others and the parent's own formula")
	combat.module_stop({})
	parts = {}
	var parent_manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/combat/manifest.json"))
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://modules/catalog.json"))
	for folder in ["attributes", "damage", "defense", "vitality", "shields", "energy", "statuses", "skills", "tiers", "thorns", "rebirth"]:
		var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/combat/%s/manifest.json" % folder))
		# A part asks for this parent's major.minor line (patch releases stay compatible).
		var line: String = "^" + str(parent_manifest["version"]).rsplit(".", true, 1)[0] + "."
		check(manifest["id"] == "combat-" + folder and str(manifest["requires"]["combat"]).begins_with(line), "%s requires this parent version" % folder)
		check(catalog.has("res://modules/combat/%s/manifest.json" % folder), "%s is in the module catalog" % folder)


## Life regeneration, Lucky Repair and the other hit effects, Barrier and Fortify.
func test_life_parts() -> void:
	var world := FakeWorld.new()
	var realtime := FakeRealtime.new()
	var config := parts_config()
	config["regen_per_second"] = 0.0
	config["regen_delay"] = 0.0

	# life_regen is a plain row the parent reads: flat life per second, never above maximum.
	var quiet := config.duplicate()
	quiet["spawns"] = []
	var combat := start_module(world, realtime, quiet, ["classes"])
	join(world, combat, 1, "Warrior")
	combat.fighters[1]["hp"] = 100.0
	combat.fighters[1]["stats"]["life_regen"] = 10.0
	combat.step(1.0, 10000)
	check(is_equal_approx(combat.fighters[1]["hp"], 110.0), "life_regen heals a flat amount per second")
	combat.fighters[1]["stats"]["life_regen"] = 99999.0
	combat.step(1.0, 11000)
	check(combat.fighters[1]["hp"] == 260.0, "life_regen is capped at 1000 a second and at maximum life")
	combat.module_stop({})

	# Vitality: life on hit and Lucky Repair scale with healing; lifesteal is a share of damage dealt.
	combat = start_module(world, realtime, config, ["classes", "vitality"])
	join(world, combat, 1, "Warrior")
	var fighter: Dictionary = combat.fighters[1]
	var vitality: Object = parts["vitality"]
	var landed := {"hits": [{"lucky": false}]}
	fighter["stats"]["life_on_hit"] = 10.0
	fighter["stats"]["heal"] = 1.5
	fighter["hp"] = 100.0
	vitality.combat_player_hit(1, fighter, landed, 50.0)
	check(is_equal_approx(fighter["hp"], 115.0), "life on hit is multiplied by healing")
	fighter["stats"]["life_on_hit"] = 0.0
	fighter["stats"]["heal"] = 1.0
	fighter["hp"] = 100.0
	vitality.combat_player_hit(1, fighter, {"hits": [{"lucky": true}, {"lucky": true}]}, 50.0)
	check(is_equal_approx(fighter["hp"], 100.0 + 260.0 * 0.015 * 2.0), "each lucky hit repairs 1.5% of maximum life")
	fighter["stats"]["heal"] = 2.0
	fighter["hp"] = 100.0
	vitality.combat_player_hit(1, fighter, {"hits": [{"lucky": true}]}, 50.0)
	check(is_equal_approx(fighter["hp"], 100.0 + 260.0 * 0.015 * 2.0), "Lucky Repair is multiplied by healing")
	fighter["stats"]["heal"] = 1.0
	fighter["stats"]["lifesteal"] = 0.25
	fighter["hp"] = 100.0
	vitality.combat_player_hit(1, fighter, landed, 40.0)
	check(is_equal_approx(fighter["hp"], 110.0), "lifesteal returns its share of the damage dealt")
	fighter["stats"]["lifesteal"] = 9.0
	fighter["hp"] = 100.0
	vitality.combat_player_hit(1, fighter, landed, 100.0)
	check(is_equal_approx(fighter["hp"], 130.0), "lifesteal is capped at 30%")
	fighter["hp"] = 255.0
	vitality.combat_player_hit(1, fighter, landed, 100.0)
	check(fighter["hp"] == 260.0, "life never goes above maximum")
	fighter["hp"] = 100.0
	vitality.combat_player_hit(1, fighter, landed, 0.0)
	check(fighter["hp"] == 100.0, "a swing that did no damage heals nobody")
	fighter["dead_ms"] = 5
	fighter["hp"] = 0.0
	vitality.combat_player_hit(1, fighter, landed, 100.0)
	check(fighter["hp"] == 0.0, "a dead player is not healed")
	fighter["dead_ms"] = 0
	# Wired through a real attack: the heal can only be at least the lifesteal share.
	var raider: Dictionary = combat.mobs[0]
	var steal_checked := false
	for attempt in 40:
		fighter["hp"] = 100.0
		fighter["swing_ms"] = 0
		var before := float(raider["hp"])
		combat.attack(1, raider["id"], 1000 + attempt * 5000)
		var dealt := before - float(raider["hp"])
		if dealt > 0.0:
			check(fighter["hp"] >= 100.0 + dealt * 0.3 - 0.001, "a real swing steals life")
			steal_checked = true
			break
	check(steal_checked, "a swing landed")
	parts["vitality"].module_stop({})
	fighter["hp"] = 100.0
	fighter["swing_ms"] = 0
	raider["hp"] = float(raider["kind"]["life"])
	raider["dead_ms"] = 0
	combat.attack(1, raider["id"], 900000)
	check(fighter["hp"] == 100.0, "without vitality a hit heals nobody")
	combat.module_stop({})

	# Shields: Barrier soaks first, Fortify next, 10% cut while fortified, Barrier fades.
	combat = start_module(world, realtime, config, ["classes", "shields"])
	join(world, combat, 1, "Warrior")
	fighter = combat.fighters[1]
	check(fighter["barrier"] == 0.0 and fighter["fortify"] == 0.0 and combat.absorb_damage(fighter, 50.0) == 50.0, "a new player has no shields")
	check(parts["shields"].grant_barrier(1, 30.0) and not parts["shields"].grant_barrier(1, -5.0) and not parts["shields"].grant_barrier(99, 5.0), "grants need a known player and a positive amount")
	check(combat.absorb_damage(fighter, 50.0) == 20.0 and fighter["barrier"] == 0.0, "Barrier soaks first")
	parts["shields"].grant_fortify(1, 40.0)
	check(is_equal_approx(combat.absorb_damage(fighter, 25.0), 0.0) and is_equal_approx(fighter["fortify"], 15.0), "Fortify soaks what Barrier leaves")
	parts["shields"].grant_fortify(1, 99999.0)
	check(fighter["fortify"] == 260.0, "Fortify never exceeds maximum life")
	fighter["hp"] = 200.0
	check(is_equal_approx(combat.absorb_damage(fighter, 100.0), 0.0) and is_equal_approx(fighter["fortify"], 170.0), "Fortify soaks damage after the fortified cut (100 x 0.9 = 90)")
	fighter["hp"] = 100.0
	fighter["fortify"] = 100.0
	parts["shields"].grant_barrier(1, 50.0)
	check(is_equal_approx(combat.absorb_damage(fighter, 80.0), 0.0), "Barrier then the fortified cut then Fortify")
	fighter["fortify"] = 0.0
	fighter["barrier"] = 100.0
	parts["shields"].combat_tick(10000)
	parts["shields"].combat_tick(11000)
	check(is_equal_approx(fighter["barrier"], 74.0), "Barrier fades 10%% of maximum life a second (got %s)" % str(fighter["barrier"]))
	parts["shields"].module_stop({})
	fighter["barrier"] = 50.0
	check(combat.absorb_damage(fighter, 40.0) == 40.0, "without shields all damage goes to life")
	combat.module_stop({})
	parts = {}


## Energy: costs, refusal, regeneration, the Cell, and the part switched off.
func test_energy() -> void:
	check(Energy.cost_of({}) == 8.0 and Energy.cost_of({"energy_cost": 22.0}) == 22.0, "a swing costs 8 Energy unless the weapon says otherwise")
	check(Energy.cost_of({"energy_cost": 20.0, "cost_reduction": 0.25}) == 15.0, "cost reduction cuts the cost")
	check(Energy.cost_of({"energy_cost": 20.0, "cost_reduction": 9.0}) == 10.0, "cost reduction is capped at 50%")
	check(Energy.cost_of({"energy_cost": 1.0, "cost_reduction": 0.5}) == 1.0 and Energy.cost_of({"energy_cost": -5.0}) == 1.0, "a swing never costs less than 1")
	check(Energy.max_of({}) == 100.0 and Energy.max_of({"energy": 150.0}) == 150.0 and Energy.max_of({"energy": -3.0}) == 1.0, "maximum Energy is 100 unless a stat says otherwise")

	var world := FakeWorld.new()
	var realtime := FakeRealtime.new()
	var config := parts_config()
	config["regen_per_second"] = 0.0
	# The original IRONCLAD energy: swings cost it and it refills at full speed.
	config["swings_cost_mana"] = true
	config["regen_scale"] = 1.0
	var combat := start_module(world, realtime, config, ["classes", "energy"])
	join(world, combat, 1, "Warrior")
	var fighter: Dictionary = combat.fighters[1]
	var energy: Object = parts["energy"]
	check(fighter["energy"] == 100.0 and realtime.ops(1, "ready")[0]["msg"]["energy"] == 100.0, "a new player starts with full Energy, and the client is told the maximum")
	var raider: Dictionary = combat.mobs[0]
	raider["hp"] = 1000000.0
	check(combat.attack(1, raider["id"], 1000) == "" and fighter["energy"] == 92.0, "a swing spends 8 Energy")
	check(combat.attack(1, raider["id"], 1100) == "cooldown" and fighter["energy"] == 92.0, "a swing refused for another reason costs nothing")
	fighter["energy"] = 5.0
	fighter["swing_ms"] = 0
	check(combat.attack(1, raider["id"], 90000) == "energy" and fighter["energy"] == 5.0 and fighter["swing_ms"] == 0, "too little Energy refuses the swing and spends nothing")
	# Regeneration: 20 a second, capped at the maximum, one second of time counted at most per tick.
	energy.combat_tick(10000)
	energy.combat_tick(10500)
	check(is_equal_approx(fighter["energy"], 15.0), "Energy regenerates 20 a second (half a second adds 10)")
	fighter["stats"]["regen"] = 40.0
	fighter["stats"]["resource_generation"] = 0.5
	energy.combat_tick(11000)
	check(is_equal_approx(fighter["energy"], 45.0), "resource generation multiplies regeneration (40 x 1.5 x 0.5s)")
	energy.combat_tick(60000)
	check(is_equal_approx(fighter["energy"], 100.0), "regeneration stops at the maximum")
	fighter["energy"] = 0.0
	fighter["dead_ms"] = 1
	energy.combat_tick(61000)
	check(fighter["energy"] == 0.0 and not energy.use_mana_potion(1) and not energy.restore(1, 10.0), "a dead player neither regenerates nor drinks a potion")
	fighter["dead_ms"] = 0
	# The Mana Potion: 60 Energy now, then 0.4 a second for 10 seconds.
	fighter["stats"]["regen"] = 0.0
	check(energy.use_mana_potion(1) and fighter["energy"] == 60.0, "a Mana Potion restores 60 Energy at once")
	for second in range(2, 12):
		energy.combat_tick(61000 + second * 1000)
	check(is_equal_approx(fighter["energy"], 64.0) and not fighter.has("potion_left"), "and 0.4 a second for 10 seconds after (4 in all)")
	energy.combat_tick(73000)
	check(is_equal_approx(fighter["energy"], 64.0), "then it stops")
	fighter["energy"] = 95.0
	check(energy.use_mana_potion(1) and fighter["energy"] == 100.0, "a Mana Potion never overfills")
	fighter["energy"] = 0.0
	energy.use_mana_potion(1)
	energy.combat_tick(74000)
	energy.use_mana_potion(1)
	check(fighter["potion_left"] == 10.0, "drinking again restarts the time instead of stacking")
	fighter["dead_ms"] = 1
	energy.combat_tick(75000)
	check(not fighter.has("potion_left"), "dying ends it")
	fighter["dead_ms"] = 0
	check(not energy.use_mana_potion(99) and not energy.restore(1, -5.0) and not energy.restore(1, NAN), "a potion needs a known player; bad amounts do nothing")
	# Switched off, swings are free.
	parts["energy"].module_stop({})
	fighter["swing_ms"] = 0
	fighter["energy"] = 0.0
	check(combat.attack(1, raider["id"], 200000) == "", "without the energy part swings are free")
	combat.module_stop({})
	# With attributes: Willpower raises regeneration, which this part uses.
	combat = start_module(world, realtime, config, ["classes", "attributes", "energy"])
	join(world, combat, 2, "Cleric")
	check(is_equal_approx(combat.fighters[2]["stats"]["regen"], 20.0 + 18.0 * 0.2), "Willpower feeds Energy regeneration (the Cleric is the Willpower class)")
	combat.module_stop({})
	parts = {}


## Statuses: timers, refresh, damage over time and kill credit, purging, and each status's effect.
	test_energy_for_spells()


## The game's MP: basic attacks are free and it refills slowly, so spells drain it.
func test_energy_for_spells() -> void:
	var world := FakeWorld.new()
	var realtime := FakeRealtime.new()
	var config := parts_config()
	config["regen_per_second"] = 0.0
	var combat := start_module(world, realtime, config, ["classes", "energy"])
	join(world, combat, 1, "Warrior")
	var fighter: Dictionary = combat.fighters[1]
	var energy: Object = parts["energy"]
	check(not energy.swings_cost_mana and is_equal_approx(energy.regen_scale, 0.15), "by default swings are free and MP refills slowly")
	var raider: Dictionary = combat.mobs[0]
	raider["hp"] = 1000000.0
	raider["p"] = world.places[1] + Vector3(1, 0, 0)
	check(combat.attack(1, raider["id"], 1000) == "" and fighter["energy"] == 100.0, "a basic attack spends no MP")
	fighter["energy"] = 0.0
	energy.combat_tick(20000)
	energy.combat_tick(21000)
	check(is_equal_approx(fighter["energy"], float(fighter["stats"].get("regen", 20.0)) * 0.15), "MP refills at 15% of the old speed (3 a second at base)")
	combat.module_stop({})

func test_statuses() -> void:
	var afflicted := {}
	check(Statuses.apply(afflicted, "burning", 0.0, 10.0, 7) and afflicted["burning"] == 4.0 and afflicted["status_dot"]["burning"] == 10.0, "a status lasts its usual time, burning 4 seconds")
	check(Statuses.apply(afflicted, "staggered") and afflicted["staggered"] == 1.25, "staggered lasts 1.25 seconds")
	check(Statuses.apply(afflicted, "burning", 2.0, 5.0) and afflicted["burning"] == 4.0 and afflicted["status_dot"]["burning"] == 10.0, "applying again keeps the longer time left and the stronger damage")
	check(Statuses.apply(afflicted, "burning", 9.0) and afflicted["burning"] == 9.0 and afflicted["status_dot"]["burning"] == 10.0, "applying again with longer time refreshes it, and keeps the stronger damage")
	check(not Statuses.apply(afflicted, "bogus") and not Statuses.apply(afflicted, "burning", INF) and not afflicted.has("bogus"), "unknown statuses and infinite times are refused")
	check(Statuses.apply(afflicted, "poisoned", 9999.0, -5.0) and afflicted["poisoned"] == 60.0 and afflicted["status_dot"]["poisoned"] == 0.0, "time is capped at a minute and damage over time never negative")
	check(Statuses.purge_control(afflicted) == 1 and not afflicted.has("staggered"), "purging control removes staggered")
	check(Statuses.purge(afflicted, 1) == 1 and not afflicted.has("poisoned") and afflicted.has("burning"), "purge removes the status with most time left first")
	check(Statuses.purge(afflicted, 5) == 1 and Statuses.purge({}, 3) == 0 and afflicted["status_dot"].is_empty(), "purge stops when nothing is left")

	var world := FakeWorld.new()
	var realtime := FakeRealtime.new()
	var config := parts_config()
	config["regen_per_second"] = 0.0
	var combat := start_module(world, realtime, config, ["classes", "damage", "vitality", "statuses"])
	join(world, combat, 1, "Warrior")
	var fighter: Dictionary = combat.fighters[1]
	var raider: Dictionary = combat.mobs[0]
	var statuses: Object = parts["statuses"]
	check(statuses.afflict_mob(raider["id"], "vulnerable") and raider["kind"]["vulnerable"] == 3.0, "a monster can be afflicted")
	check(not statuses.afflict_mob(99, "burning") and not statuses.afflict_player(99, "burning"), "unknown targets are refused")

	# Timers run down and expire; one tick counts at most a second.
	statuses.combat_tick(1000)
	statuses.combat_tick(2000)
	check(is_equal_approx(raider["kind"]["vulnerable"], 2.0), "a second off the clock")
	statuses.combat_tick(3000)
	statuses.combat_tick(4000)
	check(not raider["kind"].has("vulnerable"), "an expired status is removed")
	statuses.combat_tick(90000)
	check(not raider["kind"].has("vulnerable"), "a long gap counts as one second at most")

	# Damage over time: unmitigated, credited to the source, and it can kill.
	raider["hp"] = 100.0
	check(statuses.afflict_mob(raider["id"], "burning", 4.0, 30.0, 1), "burn the raider")
	statuses.combat_tick(91000)
	check(is_equal_approx(raider["hp"], 70.0) and is_equal_approx(raider["hurt_by"][1], 30.0), "burning does its damage a second and credits the source")
	statuses.combat_tick(92000)
	statuses.combat_tick(93000)
	statuses.combat_tick(94000)
	check(raider["dead_ms"] == 94000 and raider["hp"] == 0.0, "damage over time can kill a monster")
	check(realtime.ops(1, "die").size() >= 1, "clients are told it died")
	statuses.combat_tick(95000)
	check(raider["dead_ms"] == 94000, "a dead monster is left alone")
	raider["dead_ms"] = 0
	raider["hp"] = 140.0
	raider["kind"] = raider["pool"]["scrap_raider"].duplicate()
	fighter["hp"] = 100.0
	statuses.afflict_player(1, "poisoned", 5.0, 40.0)
	statuses.combat_tick(96000)
	check(is_equal_approx(fighter["hp"], 60.0) and fighter["hurt_ms"] == 96000, "poison hurts a player and counts as being hurt")
	statuses.afflict_player(1, "burning", 5.0, 200.0)
	statuses.combat_tick(97000)
	check(fighter["hp"] == 0.0 and fighter["dead_ms"] == 97000 and realtime.ops(1, "die").size() >= 2, "damage over time can kill a player")

	# Effects: shocked hits softer, chilled and staggered slow a monster, corrupted cuts healing.
	var swing := {"damage": [100.0, 100.0], "type": "physical", "hits": 1, "level": 1, "life": 260}
	check(one_hit(swing, {}, [statuses]) == 100, "no status, no change")
	swing["shocked"] = 2.0
	check(one_hit(swing, {}, [statuses]) == 85, "a shocked attacker deals 15% less")
	var plain := {"speed": 4.0}
	check(statuses.combat_speed_scale(plain) == 1.0 and statuses.combat_speed_scale({"chilled": 1.0}) == 0.75 and statuses.combat_speed_scale({"chilled": 1.0, "staggered": 1.0}) == 0.0, "chilled slows by a quarter and staggered stops")
	raider["kind"]["chilled"] = 1.0
	check(is_equal_approx(combat.mob_speed(raider), float(raider["kind"]["speed"]) * 0.75), "the parent applies the speed scale")
	var vulnerable_hit := {"damage": [100.0, 100.0], "type": "physical", "hits": 1, "level": 1}
	check(one_hit(vulnerable_hit, {"vulnerable": 1.0}, [Damage.new()]) == 120, "vulnerable is read by combat-damage")
	fighter["dead_ms"] = 0
	fighter["stats"] = {"life": 260, "heal": 1.0, "life_on_hit": 10.0, "corrupted": 2.0}
	fighter["hp"] = 100.0
	parts["vitality"].combat_player_hit(1, fighter, {"hits": [{"lucky": false}]}, 50.0)
	check(is_equal_approx(fighter["hp"], 106.5), "corrupted cuts healing by 35%")
	combat.module_stop({})
	parts = {}

	# Without the part nothing happens.
	combat = start_module(world, realtime, config, ["classes"])
	check(combat.mob_speed(combat.mobs[0]) == float(combat.mobs[0]["kind"]["speed"]), "without statuses monsters move at full speed")
	combat.module_stop({})
	parts = {}


## A Sorcerer (Intelligence 18, Willpower 14, Dexterity 10) with a bare, easy to hit raider.
func skill_setup(with_parts: Array) -> Combat:
	var world := FakeWorld.new()
	var realtime := FakeRealtime.new()
	var config := parts_config()
	config["regen_per_second"] = 0.0
	var combat := start_module(world, realtime, config, with_parts)
	join(world, combat, 1, "Sorcerer")
	var raider: Dictionary = combat.mobs[0]
	raider["kind"]["armor"] = 0.0
	raider["kind"]["resistance"] = 0.0
	raider["kind"]["dodge"] = 0.0
	combat.fighters[1]["stats"]["damage"] = [100.0, 100.0]
	return combat


func skill_message(id: String, target: Variant = null) -> Dictionary:
	return {"op": "skill", "id": id, "target": target}


## The skills (Shock Burst, Repair Pulse, Phase Drive) and passives.
func test_skills() -> void:
	var combat := skill_setup(["classes", "attributes", "damage", "statuses", "energy", "skills"])
	var fighter: Dictionary = combat.fighters[1]
	var raider: Dictionary = combat.mobs[0]
	var skills: Object = parts["skills"]
	check(skills.combat_message(1, fighter, {"op": "attack"}, 0) == null, "messages that are not skills are not handled")
	check(skills.combat_message(1, fighter, skill_message("nope"), 0) == "skill" and skills.combat_message(1, fighter, {"op": "skill"}, 0) == "skill", "an unknown skill is refused")

	# Shock Burst: lightning for 100 x (0.65 + 18 x 0.006), shocks and exposes, spends Energy, then cools down.
	check(skills.combat_message(1, fighter, skill_message("shock_burst"), 1000) == "target", "Shock Burst needs a target")
	check(skills.combat_message(1, fighter, skill_message("shock_burst", 99), 1000) == "target", "and a monster that exists")
	check(skills.combat_message(1, fighter, skill_message("shock_burst", raider["id"]), 1000) == "", "Shock Burst fires")
	check(raider["hp"] == 140.0 - 76.0, "it hits for damage x 0.758")
	check(raider["kind"]["shocked"] == 3.0 and raider["kind"]["vulnerable"] == 3.0, "it shocks and exposes the monster")
	check(fighter["energy"] == 75.0, "it costs 25 Energy")
	check(skills.combat_message(1, fighter, skill_message("shock_burst", raider["id"]), 5000) == "cooldown" and fighter["energy"] == 75.0, "it cools down for 12 seconds and costs nothing while refused")
	check(fighter["skill_ready"]["shock_burst"] == 13000, "the cooldown ends 12 seconds on")
	raider["kind"]["shocked"] = 0.0
	raider["kind"]["vulnerable"] = 0.0
	raider["hp"] = 140.0
	check(skills.combat_message(1, fighter, skill_message("shock_burst", raider["id"]), 13000) == "" and raider["hp"] == 64.0, "after the cooldown it fires again")
	raider["hp"] = 140.0
	fighter["energy"] = 10.0
	fighter["skill_ready"] = {}
	check(skills.combat_message(1, fighter, skill_message("shock_burst", raider["id"]), 20000) == "energy" and fighter["energy"] == 10.0, "too little Energy refuses it")
	fighter["energy"] = 100.0
	fighter["stats"]["cost_reduction"] = 0.5
	fighter["stats"]["cooldown_reduction"] = 0.25
	raider["hp"] = 1000.0
	check(skills.combat_message(1, fighter, skill_message("shock_burst", raider["id"]), 30000) == "" and fighter["energy"] == 87.5 and fighter["skill_ready"]["shock_burst"] == 39000, "cost reduction halves the cost and cooldown reduction takes a quarter off the time")
	fighter["stats"].erase("cost_reduction")
	fighter["stats"].erase("cooldown_reduction")
	raider["hp"] = 10.0
	fighter["skill_ready"] = {}
	check(skills.combat_message(1, fighter, skill_message("shock_burst", raider["id"]), 50000) == "" and raider["dead_ms"] == 50000, "Shock Burst can kill")
	raider["dead_ms"] = 0
	raider["hp"] = 140.0
	fighter["skill_ready"] = {}
	var far := Vector3(0, 0.1, -20)
	var home := Vector3(0, 0.1, -48)
	combat.get("_world").places[1] = far
	check(skills.combat_message(1, fighter, skill_message("shock_burst", raider["id"]), 60000) == "range", "out of weapon range it is refused")
	combat.get("_world").places[1] = Vector3(0, 0.1, 0)
	check(skills.combat_message(1, fighter, skill_message("shock_burst", raider["id"]), 60000) == "safe", "in the safe zone it is refused")
	combat.get("_world").places[1] = home
	fighter["dead_ms"] = 5
	check(skills.combat_message(1, fighter, skill_message("repair_pulse"), 60000) == "dead", "a dead player cannot use skills")
	fighter["dead_ms"] = 0

	# Repair Pulse: heals max life x (0.12 + 0.0015 x Willpower) x healing and purges one harmful status.
	var life: float = float(fighter["stats"]["life"])
	var expected: float = life * (0.12 + 14.0 * 0.0015) * float(fighter["stats"]["heal"])
	fighter["hp"] = 1.0
	fighter["energy"] = 100.0
	Statuses.apply(fighter["stats"], "burning", 4.0, 0.0)
	Statuses.apply(fighter["stats"], "chilled", 3.0)
	fighter["skill_ready"] = {}
	check(skills.combat_message(1, fighter, skill_message("repair_pulse"), 70000) == "", "Repair Pulse fires")
	check(is_equal_approx(float(fighter["hp"]), minf(life, 1.0 + expected)), "it heals a share of maximum life")
	check(not fighter["stats"].has("burning") and fighter["stats"].has("chilled"), "it purges the status with most time left")
	check(fighter["energy"] == 70.0 and fighter["skill_ready"]["repair_pulse"] == 82000, "it costs 30 Energy and cools down for 12 seconds")
	fighter["hp"] = 1.0
	fighter["skill_ready"] = {}
	fighter["stats"]["corrupted"] = 3.0
	skills.combat_message(1, fighter, skill_message("repair_pulse"), 90000)
	check(is_equal_approx(float(fighter["hp"]), minf(life, 1.0 + expected * 0.65)), "corruption cuts the heal by 35%")
	fighter["stats"].erase("corrupted")

	# Class spells: Thunder for Sorcerers (reaches 14 m whatever is held), Heal for Clerics; both cost MP.
	var was_class: String = fighter["class"]
	var was_spells: Dictionary = skills._class_spells
	skills._class_spells = {"thunder": ["Sorcerer"], "heal": ["Cleric"]}
	fighter["skill_ready"] = {}
	fighter["energy"] = 100.0
	raider["hp"] = 140.0
	fighter["class"] = "Warrior"
	check(skills.combat_message(1, fighter, skill_message("thunder", raider["id"]), 100000) == "class" and fighter["energy"] == 100.0, "only a Sorcerer may cast Thunder")
	fighter["class"] = "Sorcerer"
	combat.get("_world").places[1] = raider["p"] + Vector3(0, 0, 12.0)
	check(skills.combat_message(1, fighter, skill_message("thunder", raider["id"]), 100000) == "" and raider["hp"] < 140.0 and fighter["energy"] == 80.0, "Thunder strikes from 12 m away and costs 20 MP")
	check(skills.combat_message(1, fighter, skill_message("thunder", raider["id"]), 101000) == "cooldown", "and cools down")
	combat.get("_world").places[1] = raider["p"] + Vector3(0, 0, 16.0)
	fighter["skill_ready"] = {}
	check(skills.combat_message(1, fighter, skill_message("thunder", raider["id"]), 110000) == "range", "beyond 14 m it is refused")
	combat.get("_world").places[1] = home
	fighter["energy"] = 10.0
	check(skills.combat_message(1, fighter, skill_message("thunder", raider["id"]), 120000) == "energy", "without the MP it is refused")
	fighter["class"] = "Cleric"
	fighter["energy"] = 100.0
	fighter["hp"] = 1.0
	check(skills.combat_message(1, fighter, skill_message("heal"), 130000) == "" and float(fighter["hp"]) > 1.0 and fighter["energy"] == 75.0, "a Cleric's Heal restores life and costs 25 MP")
	fighter["class"] = was_class
	skills._class_spells = was_spells

	# Phase Drive: purges control, adds dodge (0.2% a Dexterity point) and speed for 4 seconds.
	fighter["skill_ready"] = {}
	fighter["energy"] = 100.0
	Statuses.apply(fighter["stats"], "staggered")
	Statuses.apply(fighter["stats"], "chilled", 3.0)
	var dodge_before: float = float(fighter["stats"]["dodge"])
	check(skills.combat_message(1, fighter, skill_message("phase_drive"), 100000) == "", "Phase Drive fires")
	check(not fighter["stats"].has("staggered") and not fighter["stats"].has("chilled"), "it purges control effects")
	check(is_equal_approx(fighter["stats"]["dodge"], dodge_before + 0.02) and is_equal_approx(fighter["stats"]["speed_scale"], 1.25), "it adds dodge and speed")
	check(fighter["energy"] == 80.0 and fighter["skill_ready"]["phase_drive"] == 110000, "it costs 20 Energy and cools down for 10 seconds")
	skills.combat_tick(103999)
	check(is_equal_approx(fighter["stats"]["dodge"], dodge_before + 0.02), "it lasts 4 seconds")
	skills.combat_tick(104000)
	check(is_equal_approx(fighter["stats"]["dodge"], dodge_before) and is_equal_approx(fighter["stats"]["speed_scale"], 1.0) and not fighter.has("phase"), "and then wears off")
	fighter["skill_ready"] = {}
	skills.combat_message(1, fighter, skill_message("phase_drive"), 120000)
	fighter["skill_ready"] = {}
	skills.combat_message(1, fighter, skill_message("phase_drive"), 122000)
	check(is_equal_approx(fighter["stats"]["dodge"], dodge_before + 0.02), "using it again only refreshes it")
	skills.combat_tick(125999)
	check(fighter.has("phase"), "the refreshed time runs from the second use")
	skills.combat_tick(126000)
	check(is_equal_approx(fighter["stats"]["dodge"], dodge_before) and not fighter.has("phase"), "and the dodge is given back once")
	fighter["attributes"]["dexterity"] = 500.0
	fighter["energy"] = 100.0
	fighter["skill_ready"] = {}
	skills.combat_message(1, fighter, skill_message("phase_drive"), 130000)
	check(is_equal_approx(fighter["stats"]["dodge"], dodge_before + 0.18), "the dodge bonus is capped at 18%")

	# Passives.
	check(skills.set_passives(1, []), "no passives is allowed")
	var plain: Dictionary = fighter["stats"].duplicate(true)
	check(skills.set_passives(1, ["assault_calibration", "reactive_armor", "evasion_matrix", "reactive_armor"]) and fighter["passives"].size() == 3, "passives are set once each")
	var after: Dictionary = fighter["stats"]
	check(is_equal_approx(after["damage"][0], plain["damage"][0] * 1.08) and is_equal_approx(after["damage"][1], plain["damage"][1] * 1.08), "Assault Calibration adds 8% damage")
	check(is_equal_approx(after["armor"], plain["armor"] * 1.12) and is_equal_approx(after["damage_reduction"], 0.05), "Reactive Armor adds 12% armor and 5% damage reduction")
	check(is_equal_approx(after["dodge"], plain["dodge"] + 0.06) and is_equal_approx(after["speed_scale"], 1.06), "Evasion Matrix adds 6% dodge and 6% speed")
	check(not skills.set_passives(1, ["bogus"]) and fighter["passives"].size() == 3 and not skills.set_passives(99, []), "unknown passives and players are refused")
	check(fighter["hp"] <= float(after["life"]), "a rebuild never leaves life above maximum")
	combat.module_stop({})
	parts = {}

	# Through the parent: a skill message is routed, and a bad one is denied to the client.
	combat = skill_setup(["classes", "skills"])
	combat.realtime_message(1, "p1", skill_message("bogus"))
	var denied: Array = combat.get("_realtime").ops(1, "denied")
	check(denied.size() == 1 and denied[0]["msg"]["reason"] == "skill", "a refused skill is reported to the client")
	combat.realtime_message(1, "p1", skill_message("repair_pulse"))
	check(combat.get("_realtime").ops(1, "skill").size() == 1, "a skill that worked is reported to the client")
	var casts: Array = combat.get("_realtime").ops(1, "cast")
	check(casts.size() == 1 and casts[0]["msg"]["id"] == "repair_pulse" and casts[0]["msg"]["src"] == "p1" and casts[0]["msg"]["dst"] == "p1" and casts[0]["msg"]["level"] == 1,
		"a skill that worked is shown to everyone nearby: who cast what, at whom, at which level")
	combat.realtime_message(1, "p1", {"op": "sheet"})
	var sheets: Array = combat.get("_realtime").ops(1, "sheet")
	check(sheets.size() == 1 and sheets[0]["msg"]["stats"]["life"] == combat.fighters[1]["stats"]["life"] and sheets[0]["msg"]["stats"]["damage"].size() == 2 and sheets[0]["msg"]["level"] == combat.fighters[1]["level"], "a sheet request returns the class, level and the numeric stats")
	# Without energy skills are free; without statuses nothing is afflicted.
	fighter = combat.fighters[1]
	raider = combat.mobs[0]
	fighter["skill_ready"] = {}
	check(not fighter.has("energy") and parts["skills"].combat_message(1, fighter, skill_message("shock_burst", raider["id"]), 1000) == "", "without energy skills are free")
	check(not raider["kind"].has("shocked") and not raider["kind"].has("vulnerable"), "without statuses nothing is afflicted")
	var base_dodge: float = float(fighter["stats"]["dodge"])
	check(parts["skills"].set_passives(1, ["evasion_matrix"]) and is_equal_approx(fighter["stats"]["dodge"], base_dodge + 0.06), "passives work alone")
	combat.module_stop({})
	parts = {}
	combat = skill_setup(["classes"])
	combat.realtime_message(1, "p1", skill_message("repair_pulse"))
	check(combat.get("_realtime").ops(1, "denied").is_empty() and combat.get("_realtime").ops(1, "skill").is_empty(), "without the skills part a skill message is ignored")
	combat.module_stop({})
	parts = {}


## One monster of `tier` (life 100, damage 10, no armor) fighting one soft player (life 10000, no
## defense) standing 2 metres away.
func tier_setup(tier: String, with_parts: Array, kind_type: String = "physical") -> Combat:
	var world := FakeWorld.new()
	var realtime := FakeRealtime.new()
	var config := parts_config()
	config["regen_per_second"] = 0.0
	config["monsters"] = {"m": {"name": "Test", "life": 100, "armor": 0, "resistance": 0, "damage": [10, 10],
		"type": kind_type, "range": 2.0, "interval": 1.0, "crit": 0.0, "dodge": 0.0, "aggro": 6.0, "leash": 10.0,
		"speed": 4.0, "respawn": 5.0, "level": 1, "tier": tier}}
	config["spawns"] = [{"kind": "m", "p": [0.0, 0.1, -50.0], "count": 1, "radius": 0.0}]
	var combat := start_module(world, realtime, config, with_parts)
	join(world, combat, 1, "Warrior")
	var fighter: Dictionary = combat.fighters[1]
	fighter["stats"].merge({"armor": 0.0, "resistance": 0.0, "dodge": 0.0, "life": 10000}, true)
	fighter["hp"] = 10000.0
	return combat


func test_tiers() -> void:
	# Multipliers per tier, and the type a tier brings.
	var expected := {
		"regular": [100, 10.0, "physical"], "elite": [145, 11.2, "physical"], "enhanced": [165, 11.8, "physical"],
		"boss": [250, 12.5, "fire"], "uber": [370, 13.8, "shadow"], "world": [520, 14.8, "lightning"]}
	for tier: String in expected:
		var combat := tier_setup(tier, ["classes", "tiers"])
		var mob: Dictionary = combat.mobs[0]
		check(mob["kind"]["life"] == expected[tier][0] and mob["hp"] == float(expected[tier][0]), "%s life" % tier)
		check(is_equal_approx(mob["kind"]["damage"][0], expected[tier][1]) and is_equal_approx(mob["kind"]["damage"][1], expected[tier][1]), "%s damage" % tier)
		check(mob["kind"]["type"] == expected[tier][2], "%s damage type" % tier)
		combat.module_stop({})
		parts = {}
	var cold := tier_setup("boss", ["classes", "tiers"], "cold")
	check(cold.mobs[0]["kind"]["type"] == "cold", "a monster that already deals a realm keeps it")
	cold.module_stop({})
	parts = {}
	var plain := tier_setup("elite", ["classes"])
	check(plain.mobs[0]["kind"]["life"] == 100 and plain.absorb_mob(plain.mobs[0], 20.0) == 20.0, "without the tiers part a monster is as configured and unshielded")
	plain.module_stop({})
	parts = {}

	# Elite shield: 18% of life soaks damage first, and refills at full life.
	var combat := tier_setup("elite", ["classes", "tiers"])
	var elite: Dictionary = combat.mobs[0]
	var blow := {"damage": [20.0, 20.0], "type": "physical", "hits": 1, "level": 1}
	check(is_equal_approx(elite["kind"]["shield"], 26.1), "an elite has a shield of 18% of its life")
	var outcome: Dictionary = combat.strike(1, elite, blow, 1000)
	check(outcome["amount"] == 20 and elite["hp"] == 145.0 and is_equal_approx(elite["kind"]["shield"], 6.1), "the shield soaks the hit, which still shows its full size")
	combat.strike(1, elite, blow, 2000)
	check(is_equal_approx(elite["hp"], 145.0 - 13.9) and elite["kind"]["shield"] == 0.0, "what the shield cannot soak hurts")
	elite["hp"] = float(elite["kind"]["life"])
	parts["tiers"].combat_tick(3000)
	check(is_equal_approx(elite["kind"]["shield"], 26.1), "a full-life elite renews its shield")
	elite["hp"] = 1.0
	elite["dead_ms"] = 3000
	combat._roll_spawn(elite)
	check(elite["kind"]["life"] == 145 and elite["hp"] == 145.0 and is_equal_approx(elite["kind"]["shield"], 26.1), "a respawn is tiered once, not twice, and starts at full life and shield")
	combat.module_stop({})
	parts = {}

	# Enhanced: a shock nova every 8 seconds while it fights, to players in range outside the safe zone.
	combat = tier_setup("enhanced", ["classes", "statuses", "tiers"])
	var enhanced: Dictionary = combat.mobs[0]
	var fighter: Dictionary = combat.fighters[1]
	var tiers: Object = parts["tiers"]
	tiers.combat_tick(1000)
	check(fighter["hp"] == 10000.0, "no nova while it has no target")
	enhanced["target"] = 1
	tiers.combat_tick(2000)
	check(fighter["hp"] == 10000.0 - 12.0 and fighter["stats"]["shocked"] == 3.0, "the nova hits (118% of 10, rounded) and shocks")
	tiers.combat_tick(9999)
	check(fighter["hp"] == 10000.0 - 12.0, "the next nova is 8 seconds on")
	tiers.combat_tick(10000)
	check(fighter["hp"] == 10000.0 - 24.0, "and then it comes")
	combat.get("_world").places[1] = Vector3(0, 0.1, -40)
	tiers.combat_tick(18000)
	check(fighter["hp"] == 10000.0 - 24.0, "a player out of range is not hit")
	combat.get("_world").places[1] = Vector3(0, 0.1, 0)
	tiers.combat_tick(26000)
	check(fighter["hp"] == 10000.0 - 24.0, "nor one in the safe zone")
	combat.module_stop({})
	parts = {}

	# Boss: three phases, each stronger and ending in a burning nova.
	combat = tier_setup("boss", ["classes", "statuses", "tiers"])
	var boss: Dictionary = combat.mobs[0]
	fighter = combat.fighters[1]
	tiers = parts["tiers"]
	tiers.combat_tick(1000)
	check(boss["phase"] == 1 and fighter["hp"] == 10000.0, "phase one at full life, no nova")
	boss["hp"] = 160.0
	tiers.combat_tick(2000)
	check(boss["phase"] == 2 and is_equal_approx(boss["kind"]["damage"][0], 13.75), "at 66% life it enters phase two, 10% stronger")
	check(fighter["hp"] == 10000.0 - 14.0 and fighter["stats"]["burning"] == 4.0 and is_equal_approx(fighter["stats"]["status_dot"]["burning"], 3.5), "and sends a nova that burns for a quarter of the hit each second")
	parts["statuses"].combat_tick(2500)
	parts["statuses"].combat_tick(3500)
	check(is_equal_approx(fighter["hp"], 10000.0 - 14.0 - 3.5), "the burn does its damage")
	var before: float = fighter["hp"]
	boss["hp"] = 80.0
	tiers.combat_tick(4000)
	check(boss["phase"] == 3 and is_equal_approx(boss["kind"]["damage"][0], 15.125) and fighter["hp"] < before, "at 33% it enters phase three, with another nova")
	boss["hp"] = 250.0
	before = fighter["hp"]
	tiers.combat_tick(5000)
	check(boss["phase"] == 1 and is_equal_approx(boss["kind"]["damage"][0], 12.5), "back at full life it is phase one again")
	check(fighter["hp"] == before, "stepping back down sends no nova")
	combat.module_stop({})
	parts = {}

	# Uber and world monsters pass on their status for part of their hits.
	for pair: Array in [["uber", "corrupted"], ["world", "shocked"]]:
		combat = tier_setup(pair[0], ["classes", "statuses", "tiers"])
		var strong: Dictionary = combat.mobs[0]
		fighter = combat.fighters[1]
		var passed := 0
		for _i in 200:
			parts["tiers"].combat_monster_hit(strong, 1, {"amount": 10}, 1000)
			if fighter["stats"].has(pair[1]):
				passed += 1
				Statuses.clear(fighter["stats"], pair[1])
		check(passed > 35 and passed < 85, "%s hits pass on %s about 30%% of the time (got %d/200)" % [pair[0], pair[1], passed])
		for _i in 50:
			parts["tiers"].combat_monster_hit(strong, 1, {"amount": 0}, 1000)
		check(not fighter["stats"].has(pair[1]), "a hit that did nothing passes nothing")
		combat.module_stop({})
		parts = {}
	# A real hit from a monster goes through the parent's hit_player and the hook.
	combat = tier_setup("world", ["classes", "statuses", "tiers"])
	var colossus: Dictionary = combat.mobs[0]
	fighter = combat.fighters[1]
	var landed: Dictionary = combat.hit_player(colossus, 1, colossus["kind"], 5000)
	check(landed["amount"] == 15 and fighter["hp"] == 10000.0 - 15.0 and fighter["hurt_ms"] == 5000, "a monster hit takes life through hit_player")
	fighter["hp"] = 5.0
	combat.hit_player(colossus, 1, colossus["kind"], 6000)
	check(fighter["dead_ms"] == 6000 and fighter["hp"] == 0.0, "and kills a player whose life runs out")
	check(combat.fighters_near(Vector3(0, 0.1, -50), 6.0).is_empty(), "a dead player is not near anyone")
	combat.module_stop({})
	parts = {}

	# Without statuses the tiers part still hurts but afflicts nothing.
	combat = tier_setup("boss", ["classes", "tiers"])
	fighter = combat.fighters[1]
	combat.mobs[0]["hp"] = 160.0
	parts["tiers"].combat_tick(1000)
	check(fighter["hp"] == 10000.0 - 14.0 and not fighter["stats"].has("burning"), "without statuses the nova hurts but burns nothing")
	combat.module_stop({})
	parts = {}


## Thorns, life on kill, the Heal Potion and flat elemental damage.
func test_recovery_and_reflection() -> void:
	# Flat elemental damage: each element mitigated as its own type, times its power.
	var elemental := Damage.new()
	var striker := {"damage": [100.0, 100.0], "type": "physical", "hits": 1, "level": 1, "fire_damage": 50.0, "power": {"fire": 1.0}}
	check(one_hit(striker, {}, [elemental]) == 200, "flat fire damage is added to the hit (50 doubled by fire power)")
	check(one_hit(striker, {"resistance": 600.0}, [elemental]) == 150, "and mitigated by resistance, not armor (50 x 0.504 x 2)")
	striker["fire_damage"] = 0.0
	striker["cold_damage"] = 40.0
	check(one_hit(striker, {"armor": 600.0}, [elemental]) == 90, "armor guards the physical part (100 to 50), not the cold (40)")
	striker["cold_damage"] = 1e9
	check(one_hit(striker, {}, [elemental]) == 100100, "elemental damage is capped at 100000")
	var combat := skill_setup(["classes", "damage", "defense"])
	var defender := {"resistance": 600.0}
	striker = {"damage": [100.0, 100.0], "type": "physical", "hits": 1, "level": 1, "fire_damage": 50.0}
	check(one_hit(striker, defender, [parts["damage"]], 3, parts["defense"]) == int(round(100.0 + 50.0 * (1.0 - 600.0 / 1105.0))), "with the defense part elemental damage uses its resistance formula")
	combat.module_stop({})
	parts = {}

	# Thorns reflect, reduced by the monster's physical protection, and credit the player.
	combat = tier_setup("regular", ["classes", "thorns"])
	var mob: Dictionary = combat.mobs[0]
	var fighter: Dictionary = combat.fighters[1]
	fighter["stats"]["thorns"] = 30.0
	combat.hit_player(mob, 1, mob["kind"], 1000)
	check(is_equal_approx(mob["hp"], 70.0) and is_equal_approx(mob["hurt_by"][1], 30.0) and mob["last_hit_by"] == 1, "a monster that hits a thorny player takes 30 back, credited to them")
	mob["kind"]["armor"] = 600.0
	mob["hp"] = 100.0
	combat.hit_player(mob, 1, mob["kind"], 2000)
	check(is_equal_approx(mob["hp"], 100.0 - 30.0 * (1.0 - 600.0 / 1210.0)), "the monster's armor reduces what is reflected")
	parts["thorns"].combat_monster_hit(mob, 1, {"hits": [{"dodged": true}]}, 3000)
	check(is_equal_approx(mob["hp"], 100.0 - 30.0 * (1.0 - 600.0 / 1210.0)), "a dodged hit reflects nothing")
	mob["kind"]["armor"] = 0.0
	mob["hp"] = 10.0
	combat.hit_player(mob, 1, mob["kind"], 4000)
	check(mob["dead_ms"] == 4000 and mob["hp"] == 0.0, "thorns can kill a monster")
	mob["dead_ms"] = 0
	mob["hp"] = 100.0
	fighter["hp"] = 5.0
	combat.hit_player(mob, 1, mob["kind"], 5000)
	check(fighter["dead_ms"] == 5000 and mob["hp"] == 100.0, "a hit that kills the player reflects nothing")
	fighter["dead_ms"] = 0
	fighter["hp"] = 10000.0
	fighter["stats"]["thorns"] = 0.0
	combat.hit_player(mob, 1, mob["kind"], 6000)
	check(mob["hp"] == 100.0, "no thorns, no reflection")
	combat.module_stop({})
	parts = {}
	combat = tier_setup("regular", ["classes"])
	combat.fighters[1]["stats"]["thorns"] = 30.0
	combat.hit_player(combat.mobs[0], 1, combat.mobs[0]["kind"], 1000)
	check(combat.mobs[0]["hp"] == 100.0, "without the thorns part being hit hurts nobody back")
	combat.module_stop({})
	parts = {}

	# Life on kill goes to the player who last hurt the monster; the Heal Potion heals 60 and then 0.4 a second.
	combat = tier_setup("regular", ["classes", "vitality"])
	mob = combat.mobs[0]
	fighter = combat.fighters[1]
	fighter["stats"]["life_on_kill"] = 20.0
	fighter["stats"]["heal"] = 1.5
	fighter["hp"] = 100.0
	var blow := {"damage": [1000.0, 1000.0], "type": "physical", "hits": 1, "level": 1}
	combat.strike(1, mob, blow, 1000)
	check(mob["dead_ms"] == 1000 and mob["last_hit_by"] == 1 and is_equal_approx(fighter["hp"], 130.0), "killing a monster heals life on kill times healing")
	mob["dead_ms"] = 0
	mob["hp"] = 0.0
	mob["last_hit_by"] = -1
	fighter["hp"] = 100.0
	combat.kill_mob(mob, 2000)
	check(fighter["hp"] == 100.0, "a monster nobody hurt heals nobody")
	fighter["hp"] = 100.0
	check(is_equal_approx(parts["vitality"].use_heal_potion(1), 60.0) and is_equal_approx(fighter["hp"], 160.0), "a Heal Potion restores 60 life at once")
	for second in range(1, 12):
		parts["vitality"].combat_tick(second * 1000)
	check(is_equal_approx(fighter["hp"], 164.0) and not fighter.has("potion_left"), "and 0.4 a second for 10 seconds after (4 in all)")
	parts["vitality"].combat_tick(13000)
	check(is_equal_approx(fighter["hp"], 164.0), "then it stops")
	fighter["hp"] = 9990.0
	check(is_equal_approx(parts["vitality"].use_heal_potion(1), 10.0) and fighter["hp"] == 10000.0, "it never overfills")
	fighter["stats"]["corrupted"] = 3.0
	fighter["hp"] = 100.0
	check(is_equal_approx(parts["vitality"].use_heal_potion(1), 60.0), "(corruption only matters with the statuses part running)")
	fighter["dead_ms"] = 3000
	parts["vitality"].combat_tick(14000)
	check(not fighter.has("potion_left") and parts["vitality"].use_heal_potion(1) == 0.0 and parts["vitality"].use_heal_potion(99) == 0.0, "a dead or unknown player gets nothing, and dying ends it")
	combat.module_stop({})
	parts = {}


## What the snapshot tells a client about Energy, shields, statuses, skills and monster tiers.
func test_snapshots() -> void:
	var combat := tier_setup("elite", ["classes", "energy", "shields", "statuses", "skills", "tiers"])
	var fighter: Dictionary = combat.fighters[1]
	var mob: Dictionary = combat.mobs[0]
	check(fighter["passives"] == ["reactive_armor"], "a Warrior starts with Reactive Armor (the class_passives setting)")
	var snap: Dictionary = combat.snapshot_for(1)
	var me: Dictionary = snap["me"]
	check(me["en"] == 100 and me["enmax"] == 100 and me["barrier"] == 0 and me["fortify"] == 0 and me["st"].is_empty() and me["cd"].is_empty() and me["passives"] == ["reactive_armor"], "the player's part of the snapshot")
	var row: Dictionary = snap["mobs"][0]
	check(row["tier"] == "elite" and row["shield"] == 27 and row["phase"] == 1 and row["st"].is_empty(), "a monster's part of the snapshot (shield rounds up)")
	parts["shields"].grant_barrier(1, 30.0)
	Statuses.apply(fighter["stats"], "vulnerable")
	Statuses.apply(mob["kind"], "burning", 2.7, 1.0)
	fighter["energy"] = 40.7
	parts["skills"].combat_message(1, fighter, skill_message("phase_drive"), Time.get_ticks_msec())
	snap = combat.snapshot_for(1)
	me = snap["me"]
	check(me["barrier"] == 30 and me["st"] == {"vulnerable": 3.0} and me["en"] == 20, "shields, statuses and Energy show up as they change")
	check(me["cd"].has("phase_drive") and me["cd"]["phase_drive"] > 9.0 and me["cd"]["phase_drive"] <= 10.0, "a skill cooling down shows its seconds left")
	check(is_equal_approx(snap["mobs"][0]["st"]["burning"], 2.7), "a monster's statuses show with their time left")
	combat.module_stop({})
	parts = {}
	# An unknown class has no passive; with no parts the snapshot is the base one.
	var world := FakeWorld.new()
	combat = start_module(world, FakeRealtime.new(), parts_config(), ["skills"])
	join(world, combat, 1, "Nobody")
	check(combat.fighters[1]["passives"].is_empty(), "a class without a setting starts with no passive")
	combat.module_stop({})
	parts = {}
	combat = tier_setup("regular", ["classes"])
	var keys: Array = combat.snapshot_for(1)["me"].keys()
	keys.sort()
	check(keys == ["dead", "hp", "lvl", "max"], "without parts the snapshot is the same as before")
	check(not combat.snapshot_for(1)["mobs"][0].has("tier"), "and a monster row has no tier")
	combat.module_stop({})
	parts = {}


## Rebirth: points from rebirths, spending them on attributes, saving, and the level cap.
func test_rebirth() -> void:
	var world := FakeWorld.new()
	var realtime := FakeRealtime.new()
	var documents := FakeDocuments.new()
	var config := parts_config()
	config["regen_per_second"] = 0.0
	var combat := start_module(world, realtime, config, ["classes", "progression", "attributes", "rebirth"], documents)
	join(world, combat, 1, "Warrior")
	var fighter: Dictionary = combat.fighters[1]
	var before: float = fighter["attributes"]["strength"]
	combat.realtime_message(1, "p1", {"op": "allocate", "attribute": "strength"})
	check(realtime.ops(1, "denied").back()["msg"]["reason"] == "points", "no points, nothing to spend")
	combat.realtime_message(1, "p1", {"op": "rebirth"})
	check(realtime.ops(1, "denied").back()["msg"]["reason"] == "rebirth" and fighter["rebirths"] == 0, "a low level cannot be reborn")
	# Level 140 is the cap and costs from level 70 grow; the cap is the real limit.
	var cap_result: Dictionary = parts["progression"].Progress.add_xp(139, 0, 100000000, 100.0, 1.5)
	check(cap_result["level"] == 140 and cap_result["xp"] == 0, "the level cap is 140")
	combat.set_level(1, 120)
	fighter["xp"] = 5
	combat.realtime_message(1, "p1", {"op": "rebirth"})
	check(fighter["rebirths"] == 1 and fighter["stat_points"] == 10 and fighter["level"] == 15 and fighter["xp"] == 0, "rebirth restarts at level 15 with 10 points")
	var sheet: Dictionary = realtime.ops(1, "sheet").back()["msg"]
	check(sheet["rebirths"] == 1 and sheet["points"] == 10 and sheet["rebirth_level"] == 120, "the sheet carries rebirths and points")
	combat.realtime_message(1, "p1", {"op": "allocate", "attribute": "bogus"})
	check(realtime.ops(1, "denied").back()["msg"]["reason"] == "attribute" and fighter["stat_points"] == 10, "an unknown attribute is refused")
	combat.realtime_message(1, "p1", {"op": "allocate", "attribute": "strength", "amount": 4})
	var after: float = fighter["attributes"]["strength"]
	check(fighter["stat_points"] == 6 and fighter["bonus_attributes"]["strength"] == 4 and after == combat.fighters[1]["attributes"]["strength"], "spending points adds to the attribute")
	check(after > before - 1.0 and realtime.ops(1, "sheet").back()["msg"]["points"] == 6, "the new sheet shows the points left")
	combat.realtime_message(1, "p1", {"op": "allocate", "attribute": "dexterity", "amount": 99})
	check(realtime.ops(1, "denied").back()["msg"]["reason"] == "points" and fighter["stat_points"] == 6, "spending more than you have is refused")
	check(documents.docs.has("rebirth_p_char101") and documents.docs["rebirth_p_char101"]["points"] == 6 and documents.docs["rebirth_p_char101"]["spent"]["strength"] == 4, "points and spending are saved")
	combat.module_stop({})
	parts = {}
	# The same character coming back keeps its points and spending.
	world = FakeWorld.new()
	realtime = FakeRealtime.new()
	combat = start_module(world, realtime, config, ["classes", "progression", "attributes", "rebirth"], documents)
	join(world, combat, 1, "Warrior")
	check(combat.fighters[1]["rebirths"] == 1 and combat.fighters[1]["stat_points"] == 6 and combat.fighters[1]["bonus_attributes"]["strength"] == 4, "rebirths, points and spending load on the next join")
	combat.module_stop({})
	parts = {}
	# Without the part the messages are ignored.
	world = FakeWorld.new()
	realtime = FakeRealtime.new()
	combat = start_module(world, realtime, config, ["classes", "progression", "attributes"])
	join(world, combat, 1, "Warrior")
	combat.realtime_message(1, "p1", {"op": "allocate", "attribute": "strength"})
	check(realtime.ops(1, "denied").is_empty() and realtime.ops(1, "sheet").is_empty(), "without the rebirth part nothing can be spent")
	combat.module_stop({})
	parts = {}


## The real document store answers {"ok","data"}; saved levels must survive it.
func test_real_store() -> void:
	var directory := "user://combat_real_store_test"
	DirAccess.make_dir_recursive_absolute(directory)
	var store := preload("res://module_document_store.gd").new()
	check(store.configure("combat", directory, null), "the real document store starts")
	var world := FakeWorld.new()
	var realtime := FakeRealtime.new()
	var config := parts_config()
	var combat := start_module(world, realtime, config, ["classes", "progression"], store)
	join(world, combat, 1, "Warrior")
	combat.set_level(1, 7)
	combat.fighters[1]["dirty"] = true
	combat.module_stop({})
	parts = {}
	world = FakeWorld.new()
	combat = start_module(world, FakeRealtime.new(), config, ["classes", "progression"], store)
	join(world, combat, 1, "Warrior")
	check(combat.fighters[1]["level"] == 7, "a saved level loads again through the real store")
	combat.module_stop({})
	parts = {}
