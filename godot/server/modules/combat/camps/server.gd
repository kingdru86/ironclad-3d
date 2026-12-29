extends RefCounted
## Combat: Camps, a sub-module of `combat`. Bandit camps out in the wilds, and the raids they send
## against Foundry City.
##
## Each camp in `camps` ({"id", "name", "p": [x, z], "bandits"}) holds that many bandits around a
## Bandit Chief, all monsters this part owns. At camp they behave like any monster: they guard the
## camp, roam it and chase whoever comes near.
##
## Every `raid_every_minutes` (a random time between the two numbers) one camp with enough living
## bandits sends `raid_party` of them to the nearest town gate in `gates`. Everyone in the world is
## warned. On the way, raiders fight any player or town guard within `fight_m`; the guards see them
## as soon as they reach the walls. A raid ends when:
##   - every raider has fallen: driven off;
##   - raiders have held the gate for `siege_seconds`: they loot `loot_gold` (a random amount between
##     the two numbers, never more than it holds) from the city treasury (the "economy.core"
##     service, when it runs) and go home;
##   - `raid_give_up_minutes` pass: they go home.
## Everyone hears how it ended. Raiders never step inside the town, and fallen ones come back at
## their camp after their respawn time like any monster.
##
## It stores nothing: after a restart the first raid comes after a full wait again. Switched off,
## the camps are gone and no raid comes.

const Rules := preload("res://modules/combat/rules.gd")
const BANDIT := "bandit"
const CHIEF := "bandit_chief"
## A raider this close to its gate point is holding the gate (metres).
const AT_GATE_M := 2.0
const WARNING := "warning"

## Every camp: {"id", "name", "center": Vector3, "members": [mob, ...]}.
var camps: Array = []
## The raid under way, or {}: {"camp", "party": [mob], "gate": Vector3, "started_ms",
## "held_ms" (0 until the gate is held)}.
var raid: Dictionary = {}
var raid_every_min := 20.0
var raid_every_max := 35.0
var raid_party := 3
var give_up_minutes := 6.0
var siege_seconds := 60.0
var loot_min := 40
var loot_max := 120
var gates: Array = []
var fight_m := 8.0
## When the next raid sets out (ticks, ms).
var next_raid_ms := 0
var rng := RandomNumberGenerator.new()
var _core: Object
var _services: Object
var _id := ""


func module_start(context: Dictionary) -> Variant:
	_services = context["services"]
	_core = _services.get_service("combat.core")
	if _core == null:
		return "the combat module is not running"
	var config: Dictionary = context["config"]
	var bandit: Dictionary = config.get("bandit", {}) if config.get("bandit") is Dictionary else {}
	var chief: Dictionary = config.get("chief", {}) if config.get("chief") is Dictionary else {}
	if Rules.monster_kind(bandit).is_empty() or Rules.monster_kind(chief).is_empty():
		return "the bandit or chief stats are invalid"
	var every: Variant = config.get("raid_every_minutes", [raid_every_min, raid_every_max])
	if typeof(every) == TYPE_ARRAY and every.size() == 2 and Rules._numbers(every):
		raid_every_min = clampf(float(every[0]), 0.5, 1440.0)
		raid_every_max = clampf(float(every[1]), raid_every_min, 1440.0)
	raid_party = clampi(int(Rules._number(config.get("raid_party"), raid_party)), 1, 20)
	give_up_minutes = clampf(Rules._number(config.get("raid_give_up_minutes"), give_up_minutes), 0.5, 120.0)
	siege_seconds = clampf(Rules._number(config.get("siege_seconds"), siege_seconds), 1.0, 3600.0)
	var loot: Variant = config.get("loot_gold", [loot_min, loot_max])
	if typeof(loot) == TYPE_ARRAY and loot.size() == 2 and Rules._numbers(loot):
		loot_min = clampi(int(loot[0]), 0, 1000000)
		loot_max = clampi(int(loot[1]), loot_min, 1000000)
	fight_m = clampf(Rules._number(config.get("fight_m"), fight_m), 1.0, 100.0)
	gates.clear()
	for gate: Variant in config.get("gates", []) if typeof(config.get("gates")) == TYPE_ARRAY else []:
		if typeof(gate) == TYPE_ARRAY and gate.size() == 2 and Rules._numbers(gate):
			gates.append(Vector3(float(gate[0]), 0.1, float(gate[1])))
	if gates.is_empty():
		return "the camps need at least one town gate"
	rng.randomize()
	_id = str(context["id"])
	_core.call("add_part", _id, self)
	camps.clear()
	for row: Variant in config.get("camps", []) if typeof(config.get("camps")) == TYPE_ARRAY else []:
		_make_camp(row, bandit, chief)
	_plan_next_raid(Time.get_ticks_msec())
	return true


func module_stop(_context: Dictionary) -> void:
	if _core != null:
		_core.call("remove_mobs", _id)
		_core.call("remove_part", _id)
	_core = null
	camps.clear()
	raid = {}


## Places one camp: its chief at the centre and its bandits in a ring around it. Bad rows are skipped.
func _make_camp(row: Variant, bandit: Dictionary, chief: Dictionary) -> void:
	if not row is Dictionary or not row.get("p") is Array or row["p"].size() != 2 or not Rules._numbers(row["p"]):
		return
	var center := Vector3(float(row["p"][0]), 0.1, float(row["p"][1]))
	if _core.call("in_safe_zone", center):
		return
	var camp := {"id": str(row.get("id", "camp")).left(32), "name": str(row.get("name", "Bandit camp")).left(40),
		"center": center, "members": []}
	var count := clampi(int(Rules._number(row.get("bandits"), 4.0)), 1, 30)
	var head: Dictionary = _core.call("add_mob", _id, CHIEF, chief, center)
	if not head.is_empty():
		head["camp"] = camp["id"]
		camp["members"].append(head)
	for index in count:
		var angle := TAU * index / count
		var home := center + Vector3(cos(angle), 0.0, sin(angle)) * 6.0
		var member: Dictionary = _core.call("add_mob", _id, BANDIT, bandit, home)
		if not member.is_empty():
			member["camp"] = camp["id"]
			member["roam"] = 8.0
			camp["members"].append(member)
	camps.append(camp)


func _plan_next_raid(now_ms: int) -> void:
	next_raid_ms = now_ms + int(rng.randf_range(raid_every_min, raid_every_max) * 60000.0)


# --- raids --------------------------------------------------------------------------

## Hook for the parent: runs the raid's start and end once per step.
func combat_tick(now_ms: int) -> void:
	if raid.is_empty():
		if now_ms >= next_raid_ms:
			start_raid(now_ms)
		return
	var party: Array = raid["party"]
	var standing: Array = party.filter(func(mob): return mob["dead_ms"] == 0 and mob.get("raiding", false))
	if standing.is_empty():
		_end_raid("The raid from %s was driven off." % raid["camp"]["name"])
	elif int(raid["held_ms"]) > 0 and now_ms - int(raid["held_ms"]) >= int(siege_seconds * 1000.0):
		var taken := _loot_treasury()
		var said := "Bandits from %s looted %d gold from the city treasury!" % [raid["camp"]["name"], taken] if taken > 0 \
				else "Bandits from %s found the treasury empty and fled." % raid["camp"]["name"]
		_end_raid(said)
	elif now_ms - int(raid["started_ms"]) >= int(give_up_minutes * 60000.0):
		_end_raid("The raiders from %s gave up and went home." % raid["camp"]["name"])


## Sends a raid from a random camp with enough living bandits at home. Returns the raid, or {} when
## one is already under way or no camp can send one (the next try is planned either way).
func start_raid(now_ms: int) -> Dictionary:
	_plan_next_raid(now_ms)
	if not raid.is_empty():
		return {}
	var choices: Array = []
	for camp: Dictionary in camps:
		var ready: Array = camp["members"].filter(func(mob): return mob["k"] == BANDIT and mob["dead_ms"] == 0 and int(mob["target"]) == -1)
		if ready.size() >= mini(raid_party, 2):
			choices.append({"camp": camp, "ready": ready})
	if choices.is_empty():
		return {}
	var pick: Dictionary = choices[rng.randi_range(0, choices.size() - 1)]
	var camp: Dictionary = pick["camp"]
	var gate := nearest_gate(camp["center"])
	var party: Array = pick["ready"].slice(0, raid_party)
	for mob: Dictionary in party:
		mob["raiding"] = true
		mob["returning"] = false
		mob["target"] = -1
	raid = {"camp": camp, "party": party, "gate": gate, "started_ms": now_ms, "held_ms": 0}
	_tell_everyone("Bandits from %s are raiding Foundry City from the %s!" % [camp["name"], _side_of(gate)])
	return raid


func nearest_gate(from: Vector3) -> Vector3:
	var best: Vector3 = gates[0]
	for gate: Vector3 in gates:
		if _flat(from, gate) < _flat(from, best):
			best = gate
	return best


func _end_raid(text: String) -> void:
	for mob: Dictionary in raid["party"]:
		mob["raiding"] = false
		mob["target"] = -1
		if mob["dead_ms"] == 0:
			mob["returning"] = true  # the parent walks it home and heals it there
	raid = {}
	_tell_everyone(text)


## Takes this raid's loot from the treasury. Returns how much was taken (0 without a treasury).
func _loot_treasury() -> int:
	var economy: Object = _services.get_service("economy.core") if _services != null else null
	if economy == null or not economy.has_method("balance"):
		return 0
	var amount := mini(rng.randi_range(loot_min, loot_max), int(economy.call("balance")))
	if amount <= 0 or not economy.call("spend", amount, "bandit raid", raid["camp"]["name"]):
		return 0
	return amount


func _tell_everyone(text: String) -> void:
	var fighters: Dictionary = _core.get("fighters")
	for peer_id: int in fighters:
		_core.call("send", peer_id, {"op": WARNING, "text": text})


func _side_of(gate: Vector3) -> String:
	var center: Vector2 = _core.get("safe_center")
	var offset := Vector2(gate.x - center.x, gate.z - center.y)
	if absf(offset.x) > absf(offset.y):
		return "east" if offset.x > 0.0 else "west"
	return "south" if offset.y > 0.0 else "north"


## Hook for the parent: where the camps are, sent with "ready" so the client can draw them
## (tents, fire, palisade): [{"id", "name", "p": [x, z]}].
func combat_ready_fields(_fighter: Dictionary) -> Dictionary:
	return {"camps": camps.map(func(camp): return {"id": camp["id"], "name": camp["name"],
			"p": [camp["center"].x, camp["center"].z]})}


## Hook for the parent: a fallen raider leaves the raid (it comes back at camp, not at the gate).
func combat_monster_killed(mob: Dictionary) -> void:
	if str(mob.get("owner", "")) == _id:
		mob["raiding"] = false


# --- moving and fighting ------------------------------------------------------------

## Hook for the parent: moves this part's raiders itself (everyone else, and bandits at camp,
## are left to the parent). True when it handled `mob` this step.
func combat_mob_step(mob: Dictionary, delta: float, now_ms: int) -> bool:
	if str(mob.get("owner", "")) != _id or mob["dead_ms"] != 0 or not mob.get("raiding", false) or raid.is_empty():
		return false
	mob["target"] = -1
	var foe := foe_for(mob)
	if foe.is_empty():
		var gate: Vector3 = raid["gate"]
		_walk(mob, gate, delta)
		if _flat(mob["p"], gate) <= AT_GATE_M and int(raid["held_ms"]) == 0:
			raid["held_ms"] = now_ms
		return true
	var gap := _flat(mob["p"], foe["at"])
	if gap > float(mob["kind"]["range"]):
		_walk(mob, foe["at"], delta, gap - float(mob["kind"]["range"]) * 0.8)
		return true
	if now_ms < int(mob["swing_ms"]):
		return true
	mob["swing_ms"] = now_ms + int(float(mob["kind"]["interval"]) * 1000.0)
	if foe.has("peer"):
		_core.call("hit_player", mob, int(foe["peer"]), mob["kind"], now_ms)
	else:
		_core.call("mob_hits_mob", mob, foe["mob"], now_ms)
	return true


## The nearest one a raider fights within `fight_m`: a living player outside town, or a town guard
## (any monster another part owns; wild monsters are left alone). {"peer" or "mob", "at"}, or {}.
func foe_for(mob: Dictionary) -> Dictionary:
	var best := {}
	var best_gap := fight_m
	var fighters: Dictionary = _core.get("fighters")
	for peer_id: int in fighters:
		if fighters[peer_id]["dead_ms"] != 0:
			continue
		var there: Variant = _core.call("player_position", peer_id)
		if there == null or _core.call("in_safe_zone", there):
			continue
		var gap := _flat(mob["p"], there)
		if gap <= best_gap:
			best = {"peer": peer_id, "at": there}
			best_gap = gap
	for other: Dictionary in _core.get("mobs"):
		var owner := str(other.get("owner", ""))
		if owner == _id or owner.is_empty() or other["dead_ms"] != 0:
			continue
		var gap := _flat(mob["p"], other["p"])
		if gap <= best_gap:
			best = {"mob": other, "at": other["p"]}
			best_gap = gap
	return best


## Walks `mob` toward `to` at its speed (at most `most` metres), never into the town.
func _walk(mob: Dictionary, to: Vector3, delta: float, most := INF) -> void:
	var gap := _flat(mob["p"], to)
	if gap < 0.05:
		return
	var step := minf(minf(float(_core.call("mob_speed", mob)) * delta, gap), most)
	var next: Vector3 = mob["p"] + Vector3(to.x - mob["p"].x, 0.0, to.z - mob["p"].z) * (step / gap)
	if not _core.call("in_safe_zone", next):
		mob["p"] = next


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
