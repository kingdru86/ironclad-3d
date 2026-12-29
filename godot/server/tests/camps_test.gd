extends SceneTree

# Danger and bandit camps: monsters grow stronger with distance from town (and never in it), the
# camps stand out in the wilds, a raid sets out with a warning to everyone, walks to the nearest
# gate without stepping into town, fights players and guards on the way, and ends one of three
# ways (driven off, loot from the treasury, giving up). Leaving takes the camps with it.
# Run: godot --headless --path godot/server --script tests/camps_test.gd

const CombatTest := preload("res://tests/combat_test.gd")
const Combat := preload("res://modules/combat/server.gd")
const Danger := preload("res://modules/combat/danger/server.gd")
const Camps := preload("res://modules/combat/camps/server.gd")
const Guards := preload("res://modules/combat/guards/server.gd")

var failures := 0


class Treasury:
	var gold := 100
	var spent := 0
	func balance() -> int:
		return gold
	func spend(amount: Variant, _purpose: String, _note: String = "") -> bool:
		if int(amount) <= 0 or int(amount) > gold:
			return false
		gold -= int(amount)
		spent += int(amount)
		return true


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
	var combat := Combat.new()
	combat.rng.seed = 11
	check(combat.module_start({"id": "combat", "services": services, "config": defaults("res://modules/combat/manifest.json")}) == true, "combat starts")
	services.services["combat.core"] = combat

	# Danger: extra levels by distance, and the stats that come with them.
	var danger := Danger.new()
	check(danger.module_start({"id": "combat-danger", "services": services, "config": defaults("res://modules/combat/danger/manifest.json")}) == true, "danger starts")
	check(danger.extra_levels(30.0) == 0 and danger.extra_levels(60.0) == 0, "no extra levels near town")
	check(danger.extra_levels(61.0) == 1 and danger.extra_levels(110.0) == 3 and danger.extra_levels(385.0) == 14, "one more level every 25 m past 60 m")
	var near: Dictionary = combat.add_mob("test", "scrap_raider", defaults("res://modules/combat/manifest.json")["monsters"]["scrap_raider"], Vector3(0, 0.1, -100))
	var far: Dictionary = combat.add_mob("test", "scrap_raider", defaults("res://modules/combat/manifest.json")["monsters"]["scrap_raider"], Vector3(0, 0.1, -385))
	check(int(near["kind"]["level"]) == 3 and int(far["kind"]["level"]) == 15, "a raider 100 m out is level 3, 385 m out level 15")
	check(float(far["kind"]["life"]) > float(near["kind"]["life"]) * 2.0 and float(far["kind"]["damage"][0]) > float(near["kind"]["damage"][0]) * 1.5, "farther monsters have more life and hit harder")
	check(is_equal_approx(float(far["hp"]), float(far["kind"]["life"])), "and spawn at their full, larger life")
	combat.kill_mob(far, 1)
	far["hp"] = 0.0
	combat.kill_mob(far, 1)
	combat.call("_roll_spawn", far)
	check(int(far["kind"]["level"]) == 15, "a respawn is scaled once, not again on top")
	combat.remove_mobs("test")

	# The guards, and the camps.
	var guards := Guards.new()
	check(guards.module_start({"id": "combat-guards", "services": services, "config": defaults("res://modules/combat/guards/manifest.json")}) == true, "guards start")
	var treasury := Treasury.new()
	services.services["economy.core"] = treasury
	var camps := Camps.new()
	camps.rng.seed = 3
	var config := defaults("res://modules/combat/camps/manifest.json")
	check(camps.module_start({"id": "combat-camps", "services": services, "config": config}) == true, "camps start")
	check(camps.camps.size() == 3, "three camps")
	for camp: Dictionary in camps.camps:
		var center: Vector3 = camp["center"]
		check(Vector2(center.x, center.z).length() >= 200.0, "%s is at least 200 m from town" % camp["name"])
		check(camp["members"].size() == 6 and camp["members"].filter(func(m): return m["k"] == Camps.CHIEF).size() == 1, "%s has a chief and five bandits" % camp["name"])
	var bandit: Dictionary = camps.camps[0]["members"][1]
	check(int(bandit["kind"]["level"]) > 10, "camp bandits are scaled by distance too (level %d)" % int(bandit["kind"]["level"]))
	check(camps.next_raid_ms >= 20 * 60000, "the first raid waits at least 20 minutes")
	var listed: Array = camps.combat_ready_fields({}).get("camps", [])
	check(listed.size() == 3 and listed[0]["id"] == "crows_rest" and listed[0]["p"] == [215.0, -215.0], "each player is told where the camps are")
	var bad := Camps.new()
	var broken := config.duplicate(true)
	broken["gates"] = []
	check(bad.module_start({"id": "combat-camps-2", "services": services, "config": broken}) is String, "camps refuse to start without a gate")

	# A raid: a warning for everyone, three raiders head for the nearest gate.
	world.places[1] = Vector3(0, 0.1, 0)
	combat.realtime_join(1, "ann", {"op": "join"})
	realtime.sent.clear()
	var started: Dictionary = camps.start_raid(1000)
	check(not started.is_empty() and started["party"].size() == 3, "a raid sets out with three bandits")
	var warned: Array = realtime.sent.filter(func(s): return s["msg"].get("op") == "warning" and str(s["msg"].get("text", "")).contains("raiding Foundry City"))
	check(warned.size() == 1, "everyone is warned of the raid")
	var gate: Vector3 = started["gate"]
	check(gate == camps.nearest_gate(started["camp"]["center"]), "they head for the nearest gate")
	check(camps.start_raid(1500).is_empty() and camps.raid == started, "only one raid at a time")
	# Far from any guard, a raider walks toward the gate and never into town.
	var raider: Dictionary = started["party"][0]
	var from_gate := Combat._flat(raider["p"], gate)
	for i in 50:
		combat.step(0.1, 2000 + i * 100)
	check(Combat._flat(raider["p"], gate) < from_gate - 10.0, "raiders march on the town")
	# A player in the way is attacked.
	world.places[1] = raider["p"] + Vector3(1.5, 0, 0)
	var life_before: float = combat.fighters[1]["hp"]
	for i in 30:
		combat.step(0.1, 8000 + i * 100)
	check(float(combat.fighters[1]["hp"]) < life_before, "a raider fights a player on its way")
	world.places[1] = Vector3(0, 0.1, 0)
	# Put the party at the gate: the guards come out and cut them down; the raid is driven off.
	for mob: Dictionary in started["party"]:
		mob["p"] = gate + Vector3(randf_range(-1, 1), 0, 0)
	realtime.sent.clear()
	for i in 200:
		combat.step(0.1, 20000 + i * 100)
		for mob: Dictionary in combat.mobs:
			if mob.get("raiding", false):
				check(not combat.in_safe_zone(mob["p"]), "a raider never steps into town")
	check(camps.raid.is_empty(), "the raid is over")
	check(realtime.sent.any(func(s): return s["msg"].get("op") == "warning" and str(s["msg"].get("text", "")).contains("driven off")), "everyone hears the raid was driven off")
	check(started["party"].all(func(m): return not m.get("raiding", false)), "no bandit is still raiding")

	# Without the guards, raiders who hold the gate loot the treasury and go home.
	guards.module_stop({})
	for mob: Dictionary in combat.mobs:
		if mob.get("owner", "") == "combat-camps" and mob["dead_ms"] != 0:
			mob["dead_ms"] = 0
			mob["hp"] = float(mob["kind"]["life"])
			mob["p"] = mob["home"]
	var second: Dictionary = camps.start_raid(60000)
	check(not second.is_empty(), "a second raid sets out")
	for mob: Dictionary in second["party"]:
		mob["p"] = second["gate"]
	realtime.sent.clear()
	for i in 20:
		combat.step(0.1, 61000 + i * 100)
	check(int(camps.raid.get("held_ms", 0)) > 0, "the raiders hold the gate")
	for i in 5:
		combat.step(0.1, 61000 + int(camps.siege_seconds * 1000.0) + 3000 + i * 100)
	check(camps.raid.is_empty() and treasury.spent >= camps.loot_min and treasury.spent <= camps.loot_max, "holding the gate loots %d gold from the treasury" % treasury.spent)
	check(realtime.sent.any(func(s): return str(s["msg"].get("text", "")).contains("looted")), "everyone hears what was taken")
	check(second["party"].all(func(m): return m["returning"]), "and the raiders walk home")

	# A raid that goes nowhere gives up.
	var third: Dictionary = camps.start_raid(400000)
	if not third.is_empty():
		combat.step(0.1, 400000 + int(camps.give_up_minutes * 60000.0) + 1000)
		check(camps.raid.is_empty(), "a raid gives up after its time")

	# Leaving: the camps and their bandits are gone.
	camps.module_stop({})
	check(combat.mobs.all(func(m): return m.get("owner", "") != "combat-camps"), "stopping the camps removes every bandit")
	danger.module_stop({})
	combat.module_stop({})
	print("camps test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
