extends SceneTree

# Combat rules and the combat module, with stand-ins for the realtime transport and the
# world-network "world.players" service so time and positions are exact:
# formulas, attack checks (safe zone, range, cooldown, bad input), monster aggro, chase,
# leash and respawn, player death and respawn, regeneration, snapshots, leaving, and
# progression (XP curve, kill rewards split by damage, level-ups, saving and loading).
# Run: godot --headless --path godot/server --script tests/combat_test.gd

const Rules := preload("res://modules/combat/rules.gd")
const Combat := preload("res://modules/combat/server.gd")

var failures := 0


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


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	test_rules()
	test_module()
	test_carrion()
	test_progression()
	if failures == 0:
		print("PASS: combat rules, attacks, monsters, death, respawn, regeneration, snapshots and progression")
	quit(0 if failures == 0 else 1)


func test_rules() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	check(Rules.CLASSES.keys() == ["Warrior", "Trojan", "Archer", "Mage", "Paladin", "Assassin"], "the six master-plan classes")
	check(Rules.class_stats("Nobody")["armor"] == Rules.CLASSES["Warrior"]["armor"], "unknown classes fight as Warriors")
	check(is_equal_approx(Rules.level_multiplier(1), 1.0) and is_equal_approx(Rules.level_multiplier(11), 1.04), "level multiplier")
	check(Rules.class_stats("Warrior", 11)["life"] == int(round(260 * 1.04)), "life scales with level")
	check(is_equal_approx(Rules.mitigation({"armor": 600.0}, "physical", 1), 600.0 / 1210.0), "armor mitigation formula")
	check(is_equal_approx(Rules.mitigation({"armor": 0.0, "resistance": 600.0}, "magic", 1), 600.0 / 1210.0), "magic uses resistance")
	check(Rules.mitigation({"armor": 1e9}, "physical", 1) == Rules.MAX_MITIGATION, "mitigation is capped")
	var trojan := Rules.class_stats("Trojan")
	check(Rules.resolve(trojan, {"armor": 0.0}, rng)["hits"].size() == 2, "Trojans strike twice per swing")
	var always_crit := {"damage": [10.0, 10.0], "crit": 5.0, "hits": 1, "level": 1, "type": "physical"}
	var crit_count := 0
	for _attempt in 400:
		if Rules.resolve(always_crit, {}, rng)["hits"][0]["crit"]:
			crit_count += 1
	check(crit_count > 240 and crit_count < 360, "critical chance is capped at 75%% (got %d/400)" % crit_count)
	var dodges := 0
	for _attempt in 400:
		if Rules.resolve(always_crit, {"dodge": 9.0}, rng)["hits"][0]["dodged"]:
			dodges += 1
	check(dodges > 150 and dodges < 250, "dodge is capped at 50%% (got %d/400)" % dodges)
	var feeble := {"damage": [0.1, 0.1], "crit": 0.0, "hits": 1, "level": 1}
	check(Rules.resolve(feeble, {"armor": 1e9}, rng)["amount"] == 1, "a hit that lands deals at least 1")
	check(Rules.monster_kind({"damage": "lots"}).is_empty() and Rules.monster_kind(5).is_empty(), "bad monster definitions are refused")
	check(Rules.monster_kind({"damage": [1, 2], "speed": 1e12})["speed"] == 50.0, "monster settings are clamped")


## Legacy configuration uses a training yard in the client's town plaza (the player walks
## within 15 m of the origin and spawns at 0, 4): the spawn is safe, every monster can be
## reached, stands outside the safe zone, and its leash cannot drag it off the plaza.
func check_training_yard(config: Dictionary) -> void:
	var world := FakeWorld.new()
	var combat := start_module(world, FakeRealtime.new(), config)
	check(combat.in_safe_zone(Vector3(0, 0.1, 4)), "the player spawn is safe")
	check(combat.mobs.size() >= 2, "the yard has monsters")
	for mob in combat.mobs:
		var home: Vector3 = mob["home"]
		check(absf(home.x) <= 14.0 and absf(home.z) <= 14.0, "monster %d stands on the plaza" % mob["id"])
		check(not combat.in_safe_zone(home), "monster %d stands outside the safe zone" % mob["id"])
		check(float(mob["kind"]["leash"]) <= 12.0, "monster %d stays near its post" % mob["id"])
	combat.module_stop({})


func start_module(world: FakeWorld, realtime: FakeRealtime, config: Dictionary) -> Combat:
	var services := FakeServices.new()
	services.services = {"core.realtime": realtime, "world.players": world}
	var combat := Combat.new()
	combat.rng.seed = 11
	var result: Variant = combat.module_start({"id": "combat", "services": services, "config": config})
	check(typeof(result) == TYPE_BOOL and result, "combat starts: %s" % str(result))
	return combat


func test_module() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/combat/manifest.json"))
	var shipped: Dictionary = manifest["config"]["defaults"]
	var yard := shipped.duplicate(true)
	yard.safe_center = [-6,6]
	yard.safe_half_extent = 9
	yard.spawns = [{"kind":"scrap_raider","p":[9,0,-10],"count":2,"radius":2.5},
		{"kind":"rust_hound","alternate":"carrion","chance":0.25,"p":[-8,0,-12],"count":2,"radius":1.5}]
	check_training_yard(yard)
	check_undead(shipped)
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
	world.classes[1] = "Mage"
	check(combat.realtime_join(1, "ann", {"op": "hello"}) is String, "the first message must be join")
	check(combat.realtime_join(1, "ann", {"op": "join"}) == true, "joins after the world")
	var ready: Array = realtime.ops(1, "ready")
	check(ready.size() == 1 and ready[0]["msg"]["class"] == "Mage" and ready[0]["msg"]["range"] == 18.0, "ready carries the class block")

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
	check(Rules.xp_to_next(1, 100.0, 1.5) == 100 and Rules.xp_to_next(4, 100.0, 1.5) == 800, "early costs follow base * level ^ exponent")
	var cost69 := Rules.xp_to_next(69, 100.0, 1.5)
	check(Rules.xp_to_next(70, 100.0, 1.5) == int(round(100.0 * pow(69.0, 1.5) * 1.06)), "level 70 costs 6% more than level 69")
	check(Rules.xp_to_next(139, 100.0, 1.5) > cost69 * 50 and Rules.xp_to_next(140, 100.0, 1.5) == 0, "late levels grow; the cap has no next level")
	# Rewards: 20% of a level at level 1, tier multipliers, falloff on weak monsters, none at the cap.
	check(is_equal_approx(Rules.kill_xp(1, 1, "regular", 1.0, 100.0, 1.5), 20.0), "a level-1 kill is 20% of the next level")
	check(is_equal_approx(Rules.kill_xp(1, 1, "boss", 1.0, 100.0, 1.5), 40.0), "bosses give twice as much")
	check(is_equal_approx(Rules.kill_xp(140, 140, "world", 1.0, 100.0, 1.5), 0.0), "no XP at the cap")
	var fair := Rules.kill_xp(20, 20, "regular", 1.0, 100.0, 1.5)
	check(is_equal_approx(Rules.kill_xp(20, 13, "regular", 1.0, 100.0, 1.5), fair * 0.8), "monsters 7 levels below give 20% less")
	check(is_equal_approx(Rules.kill_xp(60, 1, "regular", 1.0, 100.0, 1.5), Rules.kill_xp(60, 60, "regular", 1.0, 100.0, 1.5) * 0.1), "falloff stops at 10%")
	check(Rules.monster_kind({"damage": [1, 2], "tier": "dragon"})["tier"] == "regular", "unknown tiers are regular")
	# Adding XP: overflow crosses several levels; the cap discards the rest.
	check(Rules.add_xp(1, 0, 99, 100.0, 1.5) == {"level": 1, "xp": 99}, "below the cost stays at the level")
	check(Rules.add_xp(1, 50, 100 + 283 + 10 - 50, 100.0, 1.5) == {"level": 3, "xp": 10}, "overflow advances several levels")
	check(Rules.add_xp(139, 0, 1 << 40, 100.0, 1.5) == {"level": 140, "xp": 0}, "XP beyond the cap is discarded")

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
	var services := FakeServices.new()
	services.services = {"core.realtime": realtime, "world.players": world}
	var combat := Combat.new()
	combat.rng.seed = 5
	check(combat.module_start({"id": "combat", "services": services, "config": config, "documents": documents}) == true, "starts with a document store")
	world.places[1] = Vector3(0, 0.1, -48)
	world.places[2] = Vector3(1, 0.1, -48)
	world.classes[1] = "Warrior"
	world.classes[2] = "Warrior"
	combat.realtime_join(1, "ann", {"op": "join"})
	combat.realtime_join(2, "bob", {"op": "join"})
	check(combat.fighters[1]["level"] == 1 and combat.fighters[2]["level"] == 3 and combat.fighters[2]["xp"] == 7, "saved progress is loaded")
	check(realtime.ops(2, "ready")[0]["msg"]["level"] == 3 and realtime.ops(2, "ready")[0]["msg"]["next"] == Rules.xp_to_next(3, 100.0, 1.5), "ready carries level and the next cost")
	check(combat.fighters[2]["stats"]["life"] == Rules.class_stats("Warrior", 3)["life"], "stats follow the saved level")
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
	var ann_full := Rules.kill_xp(1, 1, "regular", 10.0, 100.0, 1.5)
	var bob_full := Rules.kill_xp(3, 1, "regular", 10.0, 100.0, 1.5)
	check(ann_gain[0]["msg"]["gain"] / ann_full > 1.2 * bob_gain[0]["msg"]["gain"] / bob_full, "the bigger share of damage earns more")
	check(absf(ann_gain[0]["msg"]["gain"] / ann_full + bob_gain[0]["msg"]["gain"] / bob_full - 1.0) < 0.02, "the shares add up to one kill")
	check(combat.fighters[1]["level"] == 2 and realtime.ops(1, "level").size() == 1, "ann levels up and it is announced")
	check(realtime.ops(2, "level").any(func(entry): return entry["msg"]["who"] == "p1"), "players nearby see the level-up")
	check(combat.fighters[1]["stats"]["life"] == Rules.class_stats("Warrior", 2)["life"] and combat.fighters[1]["hp"] == float(combat.fighters[1]["stats"]["life"]), "a level-up rescales stats and refills life")
	check(raider["hurt_by"].is_empty(), "credit is cleared after the reward")

	# Saving: while changed, at most every save_seconds; never for nothing; failures retry.
	var writes := documents.writes
	now += 30000
	combat.step(0.1, now)
	check(documents.writes == writes + 2 and documents.docs["p_char101"]["level"] == 2, "changed progress is saved")
	combat.step(0.1, now + 25000)
	check(documents.writes == writes + 2, "unchanged progress is not written again")
	combat.grant_xp(2, 3)
	documents.fail = true
	combat.step(0.1, now + 25000)
	check(combat.fighters[2]["dirty"], "a failed save stays pending")
	documents.fail = false
	combat.step(0.1, now + 50000)
	check(not combat.fighters[2]["dirty"] and documents.docs["p_char102"]["xp"] == combat.fighters[2]["xp"], "the next save succeeds")
	combat.grant_xp(1, 5)
	combat.realtime_leave(1, "ann")
	check(not combat.fighters.has(1) and documents.docs["p_char101"]["xp"] == ann_gain[0]["msg"]["xp"] + 5, "leaving saves")

	# The same character rejoining under a new peer id before the old one is dropped keeps
	# the newest progress instead of an older save.
	combat.grant_xp(2, 4)
	var bob_xp: int = combat.fighters[2]["xp"]
	world.places[9] = world.places[2]
	world.classes[9] = "Warrior"
	world.keys[9] = "p_char102"
	combat.realtime_join(9, "bob", {"op": "join"})
	check(not combat.fighters.has(2) and combat.fighters[9]["level"] == 3 and combat.fighters[9]["xp"] == bob_xp, "a rejoin takes over the live progress")
	combat.grant_xp(9, 2)
	combat.module_stop({})
	check(documents.docs["p_char102"]["xp"] == bob_xp + 2, "stopping saves unsaved progress")


func test_carrion() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/combat/manifest.json"))
	var cfg: Dictionary = manifest.config.defaults
	cfg.safe_half_extent = 1.0
	cfg.spawns = [{"kind":"rust_hound", "alternate":"carrion", "chance":1.0, "p":[0,0,-10]}]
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

func check_undead(cfg: Dictionary):
	var world := FakeWorld.new()
	var rt := FakeRealtime.new()
	var combat := start_module(world,rt,cfg)
	var seen := {}
	var walker := false
	for mob in combat.mobs:
		check(mob.home.x < -212 and mob.home.x >= -749 and absf(mob.home.z)<150,"west spawns outside city")
		walker = walker or mob.k=="undead_walker"
		if mob.k=="undead_walker":
			var looks := {}
			for i in 8:
				combat._roll_spawn(mob)
				looks[mob.looks[mob.k]] = true
			check(looks.size()==8,"walker cycles through eight appearances")
		if mob.variants.is_empty(): continue
		for i in 200:
			combat._roll_spawn(mob)
			check(mob.hp==mob.kind.life and mob.k in mob.variants,"reroll resets life and selects allowed kind")
			seen[mob.k] = true
	check(walker and seen.size()==66,"walker and complete animal roster")
	var infected: Dictionary = combat.mobs.back()
	world.places[1] = infected.home
	combat.realtime_join(1,"tester",{"op":"join"})
	combat.step(0.05,1000)
	check(infected.target==1 and not rt.ops(1,"hit").is_empty(),"infected animal attacks")
	check(combat.snapshot_for(1).mobs[0].k==infected.k,"replicated animal kind")
	var look: int = infected.looks[infected.k]
	world.places[2] = infected.home
	combat.realtime_join(2,"second",{"op":"join"})
	for peer in [1,2]:
		check(combat.snapshot_for(peer).mobs[0].look==look,"peers agree on injury")
	check(combat.attack(1,infected.id,2000)=="","player fights back")
	infected.dead_ms = 3000
	combat.step(0.05,25000)
	check(infected.dead_ms==0 and infected.k in infected.variants,"respawn retains pool")
	combat.module_stop({})
	for bad in [[], {"bad path":"Zombie"}, {"bad":1}, {"rust_hound":"Conflict"}]:
		check(Combat.new().place_monsters(cfg.monsters,[{"kind":"undead_small","p":[0,0,0],"variants":bad}])!="","invalid pool rejected")
