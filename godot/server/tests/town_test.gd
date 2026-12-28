extends SceneTree

# The walled town and what lives around it: the safe zone covers the city, monsters never walk in,
# idle monsters roam around home (never into town), and the town guards warn, then hunt, players
# who try to fight inside the walls, cut down monsters at the gates, give no rewards, and leave
# with their module. Uses the combat test's stand-ins for the world and the realtime channel.
# Run: godot --headless --path godot/server --script tests/town_test.gd

const CombatTest := preload("res://tests/combat_test.gd")
const Combat := preload("res://modules/combat/server.gd")
const Roaming := preload("res://modules/combat/roaming/server.gd")
const Guards := preload("res://modules/combat/guards/server.gd")
const Progression := preload("res://modules/combat/progression/server.gd")

var failures := 0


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
	services.services = {"core.realtime": realtime, "world.players": world}
	var config := defaults("res://modules/combat/manifest.json")
	var combat := Combat.new()
	combat.rng.seed = 5
	check(combat.module_start({"id": "combat", "services": services, "config": config}) == true, "combat starts")
	services.services["combat.core"] = combat
	# The safe zone is the walled city; every monster lives outside it.
	check(combat.in_safe_zone(Vector3(40, 0, -40)) and not combat.in_safe_zone(Vector3(50, 0, 0)), "the safe zone reaches the barricades")
	check(combat.mobs.size() == 186 and combat.mobs.all(func(m): return not combat.in_safe_zone(m["home"])), "186 monsters in 28 groups (bigger groups farther out), all outside the walls")
	world.places[1] = Vector3(0, 0.1, 0)
	combat.realtime_join(1, "ann", {"op": "join"})
	var raider: Dictionary = combat.mobs[0]
	# Fighting from town, or at something in town, is refused.
	world.places[1] = Vector3(raider["p"].x, 0.1, -41.0)
	check(combat.attack(1, raider["id"], 1000) == "safe", "no attacks from inside the walls")
	# A monster chasing someone stops at the wall.
	world.places[1] = Vector3(raider["p"].x, 0.1, -44.5)
	raider["p"] = Vector3(raider["p"].x, 0.1, -45.5)
	raider["home"] = raider["p"]
	raider["kind"]["aggro"] = 20.0
	world.places[1] = Vector3(raider["p"].x, 0.1, -41.5)  # just inside
	for i in 30:
		combat.step(0.1, 2000 + i * 100)
	check(not combat.in_safe_zone(raider["p"]), "monsters never walk into town")

	# Roaming: an idle monster wanders within its roam distance and never into town.
	var roaming := Roaming.new()
	check(roaming.module_start({"id": "combat-roaming", "services": services, "config": defaults("res://modules/combat/roaming/manifest.json")}) == true, "roaming starts")
	world.places[1] = Vector3(0, 0.1, 0)  # in town: nobody to chase
	var wanderer: Dictionary = combat.mobs[2]
	var start: Vector3 = wanderer["p"]
	var farthest := 0.0
	for i in 600:
		combat.step(0.1, 10000 + i * 100)
		farthest = maxf(farthest, Vector2(wanderer["p"].x - wanderer["home"].x, wanderer["p"].z - wanderer["home"].z).length())
		check(not combat.in_safe_zone(wanderer["p"]), "a roaming monster stays out of town")
	check(wanderer["p"] != start and farthest > 1.0, "an idle monster moves around (went %.1f m)" % farthest)
	check(farthest <= roaming.reach_of(wanderer) + 0.01, "and stays within its roam distance (%.1f of %.1f m)" % [farthest, roaming.reach_of(wanderer)])
	var still: Dictionary = combat.mobs[3]
	still["roam"] = 0.0
	still["wander"] = {}
	var held: Vector3 = still["p"]
	for i in 50:
		combat.step(0.1, 80000 + i * 100)
	check(still["p"] == held, "roam 0 keeps a monster still")

	# Guards: 10 of them at their posts, level 140, inside the walls.
	var progression := Progression.new()
	progression.module_start({"id": "combat-progression", "services": services, "config": defaults("res://modules/combat/progression/manifest.json"), "documents": CombatTest.FakeDocuments.new()})
	var guards := Guards.new()
	check(guards.module_start({"id": "combat-guards", "services": services, "config": defaults("res://modules/combat/guards/manifest.json")}) == true, "guards start")
	var posted: Array = combat.mobs.filter(func(m): return m.get("owner") == "combat-guards")
	check(posted.size() == 6 and posted.all(func(m): return combat.in_safe_zone(m["p"]) and m["kind"]["level"] == 140 and m["kind"]["no_reward"]), "6 level-140 guards at the gates and the plaza")
	var sentry: Dictionary = posted[0]
	world.places[1] = sentry["p"] + Vector3(1.0, 0, 0)
	check(combat.attack(1, sentry["id"], 90000) == "safe", "guards in town cannot be attacked")
	# Aiming at a guard, however often, is never an offence.
	realtime.sent.clear()
	for i in 5:
		combat.realtime_message(1, "ann", {"op": "attack", "target": sentry["id"]})
	check(not guards.is_outlaw(1, Time.get_ticks_msec()) and not guards.marks.has(1), "aiming at a guard never makes an outlaw")
	# Fighting a monster in town: warned twice (rapid presses count once), then an outlaw.
	realtime.sent.clear()
	for i in 3:
		guards.combat_attack_refused(1, {}, "safe", -1)
	check(realtime.ops(1, "warning").size() == 1 and not guards.is_outlaw(1, Time.get_ticks_msec()), "rapid presses count as one warning")
	for i in 2:
		guards.marks[1]["last_ms"] -= 5000
		guards.combat_attack_refused(1, {}, "safe", -1)
	check(guards.is_outlaw(1, Time.get_ticks_msec()) and realtime.ops(1, "warning").size() == 3, "after two warnings, fighting again makes an outlaw")
	var before: float = combat.fighters[1]["hp"]
	for i in 40:
		combat.step(0.1, Time.get_ticks_msec() + i * 100)
	check(combat.fighters[1]["dead_ms"] != 0 or combat.fighters[1]["hp"] < before, "the guards strike the outlaw")
	check(combat.fighters[1]["dead_ms"] != 0 and not guards.marks.has(1), "and an outlaw who falls has paid")
	# A monster at the gate is cut down, with no XP for anyone.
	var intruder: Dictionary = combat.mobs[1]
	intruder["home"] = Vector3(0, 0.1, -49.0)
	intruder["p"] = intruder["home"]
	intruder["hurt_by"] = {}
	intruder["roam"] = 0.0  # it waits at the gate rather than wandering off
	intruder["wander"] = {}
	for i in 100:
		combat.step(0.1, Time.get_ticks_msec() + 200000 + i * 100)
		if intruder["dead_ms"] != 0:
			break
	check(intruder["dead_ms"] != 0, "a monster at the gate is cut down")
	# Guards give nothing when they fall (an ordinary kill does give XP).
	combat.respawn(1, Time.get_ticks_msec() + 999999)
	sentry["hp"] = 0.0
	sentry["hurt_by"] = {1: 999.0}
	combat.kill_mob(sentry, Time.get_ticks_msec())
	var after_guard := int(combat.fighters[1].get("xp", 0))
	var prey: Dictionary = combat.mobs[4]
	prey["hp"] = 0.0
	prey["hurt_by"] = {1: 50.0}
	combat.kill_mob(prey, Time.get_ticks_msec())
	check(after_guard == 0 and int(combat.fighters[1].get("xp", 0)) > 0, "a fallen guard gives no XP; a monster does")
	# Stopping the module takes the guards away and keeps the other monsters' numbering whole.
	guards.module_stop({})
	check(combat.mobs.size() == 186 and combat.mobs.all(func(m): return not m.has("owner")), "stopping the guards removes them")
	for index in combat.mobs.size():
		check(combat.mob_by_id(index + 1) == combat.mobs[index], "monster %d keeps its number" % (index + 1))
	roaming.module_stop({})
	progression.module_stop({})
	combat.module_stop({})
	print("town test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
