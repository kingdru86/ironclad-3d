extends SceneTree

# Combat rules and the combat module, with stand-ins for the realtime transport and the
# world-network "world.players" service so time and positions are exact:
# formulas, attack checks (safe zone, range, cooldown, bad input), monster aggro, chase,
# leash and respawn, player death and respawn, regeneration, snapshots and leaving.
# Run: godot --headless --path godot/server --script tests/combat_test.gd

const Rules := preload("res://modules/combat/rules.gd")
const Combat := preload("res://modules/combat/server.gd")

var failures := 0


class FakeWorld:
	var places := {}
	var classes := {}
	var homes_sent: Array = []

	func in_world(peer_id: int) -> bool:
		return places.has(peer_id)

	func position_of(peer_id: int) -> Variant:
		return places.get(peer_id)

	func class_of(peer_id: int) -> String:
		return str(classes.get(peer_id, ""))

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
	if failures == 0:
		print("PASS: combat rules, attacks, monsters, death, respawn, regeneration and snapshots")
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


## The shipped defaults are a training yard in the client's town plaza (the player walks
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
