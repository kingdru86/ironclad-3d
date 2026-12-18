extends RefCounted
## Combat (PvE): monsters in the wilderness, player attacks, damage, death and respawn.
## The server decides every outcome; clients only ask to attack.
##
## Needs the world-network module: positions come from its "world.players" service, so a
## player can only hit what the server agrees is in reach. Runs on the core realtime
## channel "combat" (same UDP connection and peer ids as "world").
##
## Rules enforced here:
##   - A player joins combat only after joining the world; its class picks its stat block
##     (rules.gd; unknown classes fight as Warriors). Life is full on every join: it is not
##     saved yet. Level and XP are saved per character (module documents) every
##     `save_seconds` while they change and when the player leaves.
##   - An attack is accepted only when the attacker is alive and outside the safe zone, the
##     target monster is alive, the ground distance is within the class range plus
##     `range_slack_m`, and the class swing interval has passed since the last accepted
##     attack. Refused attacks are answered with "denied" and a reason.
##   - Monsters wait at home, chase the nearest living player outside the safe zone within
##     their aggro radius (or whoever hit them), attack in range on their own interval, give
##     up and walk home at full life when the target is dead, gone or in the safe zone, or
##     when they are pulled further than their leash from home. Dead monsters come back at
##     home after their respawn time. Monsters move in straight lines; there is no pathing.
##   - Players regain `regen_per_second` of their life each second after `regen_delay`
##     seconds without taking damage. A dead player cannot attack and monsters ignore it;
##     after `respawn_seconds` it may ask to respawn, which restores its life and sends it
##     to the world spawn point.
##   - Killing a monster gives XP to every player who damaged it, split by damage dealt
##     (rules.gd `kill_xp`, scaled by `kill_xp_share`). Reaching a new level rescales the
##     class stats and refills life. Level cap 140; nothing more is earned there.
##
## Messages on channel "combat" (JSON objects; positions are [x, y, z] in metres):
##   client: {"op":"join"}                     after joining "world"
##           {"op":"attack","target":<monster id>}
##           {"op":"respawn"}
##   server: {"op":"ready","class","level","xp","next","life","range","interval","respawn",
##                    "safe":{"center":[x,z],"half_extent"}}
##           {"op":"snap","me":{"hp","max","dead","lvl"},"mobs":[{"id","k","n","p","hp","max","lvl"}],
##                    "players":[{"id","hp","max","lvl"}]}       unreliable, nearest first
##           {"op":"hit","src","dst","amount","crit","dodged","hp","max"}
##                    src/dst are "p<peer id>" for players and "m<monster id>" for monsters
##           {"op":"die","who"}  {"op":"denied","reason"}  {"op":"respawned","hp","max"}
##           {"op":"xp","gain","level","xp","next"}           to the player who earned it
##           {"op":"level","who","level","hp","max"}          to everyone near a level-up

const Rules := preload("res://modules/combat/rules.gd")
const CHANNEL := "combat"
const MAX_SNAPSHOT_MOBS := 12
const MAX_SNAPSHOT_PLAYERS := 8
## Attacks arriving this much earlier than the swing interval are still accepted, so
## network jitter does not eat a player's swings.
const SWING_GRACE_MS := 100

var _realtime
var _world
var rng := RandomNumberGenerator.new()
## Settings, read from the manifest defaults or MODULE_CONFIG in module_start.
var safe_center := Vector2.ZERO
var safe_half_extent := 200.0
var range_slack_m := 1.0
var respawn_seconds := 5.0
var regen_delay := 6.0
var regen_per_second := 0.04
var interest_radius := 60.0
var snapshot_seconds := 0.1
var xp_base := 100.0
var xp_exponent := 1.5
var kill_xp_share := 0.25
var save_seconds := 20.0
var _documents

## peer id -> {"class", "stats", "hp" (float), "dead_ms" (0 alive), "swing_ms", "hurt_ms",
##             "key", "level", "xp", "dirty", "saved_ms"}
var fighters: Dictionary = {}
## Every monster: {"id", "k" (kind id), "kind", "home", "p", "hp", "target" (peer id or -1),
##                 "swing_ms", "dead_ms" (0 alive), "returning", "hurt_by" (peer id -> damage dealt)}
var mobs: Array = []
var _since_snapshot := 0.0


## Reads the settings, places the monsters and claims the "combat" channel.
func module_start(context: Dictionary) -> Variant:
	_realtime = context["services"].get_service("core.realtime")
	_world = context["services"].get_service("world.players")
	if _realtime == null or _world == null:
		return "core.realtime and world.players are required"
	var config: Dictionary = context["config"]
	var center: Variant = config.get("safe_center", [0.0, 0.0])
	if typeof(center) == TYPE_ARRAY and center.size() == 2 and Rules._numbers(center):
		safe_center = Vector2(float(center[0]), float(center[1]))
	safe_half_extent = clampf(Rules._number(config.get("safe_half_extent"), 200.0), 0.0, 100000.0)
	range_slack_m = clampf(Rules._number(config.get("range_slack_m"), 1.0), 0.0, 10.0)
	respawn_seconds = clampf(Rules._number(config.get("respawn_seconds"), 5.0), 0.0, 600.0)
	regen_delay = clampf(Rules._number(config.get("regen_delay"), 6.0), 0.0, 600.0)
	regen_per_second = clampf(Rules._number(config.get("regen_per_second"), 0.04), 0.0, 1.0)
	interest_radius = clampf(Rules._number(config.get("interest_radius"), 60.0), 5.0, 1000.0)
	snapshot_seconds = 1.0 / clampf(Rules._number(config.get("snapshot_hz"), 10.0), 1.0, 30.0)
	xp_base = clampf(Rules._number(config.get("xp_base"), 100.0), 1.0, 1e9)
	xp_exponent = clampf(Rules._number(config.get("xp_exponent"), 1.5), 0.0, 4.0)
	kill_xp_share = clampf(Rules._number(config.get("kill_xp_share"), 0.25), 0.0, 100.0)
	save_seconds = clampf(Rules._number(config.get("save_seconds"), 20.0), 1.0, 3600.0)
	_documents = context.get("documents")
	var problem := place_monsters(config.get("monsters", {}), config.get("spawns", []))
	if not problem.is_empty():
		return problem
	fighters.clear()
	if not _realtime.register_channel(context["id"], CHANNEL, self):
		return "the realtime channel \"combat\" is already taken"
	return true


func module_stop(_context: Dictionary) -> void:
	for fighter in fighters.values():
		_save(fighter, 0)
	if _realtime != null:
		_realtime.unregister_channel(CHANNEL)
	fighters.clear()
	mobs.clear()


## Builds the monster list from kind definitions and spawn groups. Returns "" or a problem.
## A spawn group {"kind", "p": [x, y, z], "count", "radius"} puts `count` monsters evenly
## on a circle of `radius` metres around `p`.
func place_monsters(kinds: Variant, spawns: Variant) -> String:
	mobs.clear()
	if not kinds is Dictionary or typeof(spawns) != TYPE_ARRAY:
		return "monsters must be an object and spawns a list"
	var checked := {}
	for kind_id in kinds:
		var kind: Dictionary = Rules.monster_kind(kinds[kind_id])
		if kind.is_empty():
			return "monster kind '%s' is invalid" % kind_id
		checked[str(kind_id)] = kind
	for group in spawns:
		if not group is Dictionary or not checked.has(str(group.get("kind", ""))):
			return "every spawn needs a known kind"
		var alternate := str(group.get("alternate", group["kind"]))
		var chance := Rules._number(group.get("chance"), 0.0)
		if not checked.has(alternate) or chance < 0.0 or chance > 1.0:
			return "invalid alternate spawn kind or chance"
		# Optional server-authored display variants share a single stat template.
		var variants: Variant = group.get("variants", {})
		if not variants is Dictionary or variants.size()>128 or (not variants.is_empty() and group.has("alternate")):
			return "invalid spawn variants"
		var choices := {}
		for key in variants:
			if not key is String or not key.is_valid_identifier() or key.length()>48 or checked.has(key):
				return "invalid spawn variant id"
			if not variants[key] is String or variants[key].strip_edges().is_empty() or variants[key].length()>32:
				return "invalid spawn variant name"
			var stats: Dictionary = checked[group.kind].duplicate()
			stats.name = variants[key]
			choices[key] = stats
		var at: Variant = group.get("p")
		if typeof(at) != TYPE_ARRAY or at.size() != 3 or not Rules._numbers(at):
			return "every spawn needs a position [x, y, z]"
		var count := clampi(int(Rules._number(group.get("count"), 1.0)), 1, 200)
		var radius := clampf(Rules._number(group.get("radius"), 0.0), 0.0, 500.0)
		for index in count:
			var angle := TAU * index / count
			var home := Vector3(float(at[0]) + cos(angle) * radius, float(at[1]), float(at[2]) + sin(angle) * radius)
			var pool := {str(group["kind"]): checked[str(group["kind"])], alternate: checked[alternate]}
			var kind: Dictionary = checked[str(group["kind"])]
			mobs.append({"id": mobs.size() + 1, "k": str(group["kind"]), "kind": kind, "home": home, "p": home,
				"hp": float(kind["life"]), "target": -1, "swing_ms": 0, "dead_ms": 0, "returning": false, "hurt_by": {},
				"variants": choices.keys(), "pool": pool if choices.is_empty() else choices, "base": str(group["kind"]), "alt": alternate, "chance": chance})
			_roll_spawn(mobs.back())
	return ""


func _roll_spawn(mob: Dictionary) -> void:
	var alt := float(mob.chance) >= 1.0 or (float(mob.chance) > 0.0 and rng.randf() < float(mob.chance))
	mob.k = mob.alt if alt else mob.base
	if not mob.variants.is_empty():
		mob.k = mob.variants[rng.randi_range(0, mob.variants.size()-1)]
	# Cycle each kind independently at a spawn point, including mixed pools.
	if mob.k.begins_with("infected_") or mob.k in ["undead_walker","carrion"]:
		if not mob.has("looks"): mob.looks = {}
		mob.looks[mob.k] = (int(mob.looks.get(mob.k, mob.id + str(mob.k).hash())) + 1) % 8
	mob.kind = mob.pool[mob.k]
	mob.hp = float(mob.kind.life)
	mob.swing_ms = 0
	mob.motion = {}
	mob.pace = 0.0
	mob.leap_ready = 0


# --- realtime ---------------------------------------------------------------

func realtime_join(peer_id: int, _user: String, message: Dictionary) -> Variant:
	if message.get("op", "") != "join":
		return "Join combat first."
	if not _world.in_world(peer_id):
		return "Join the world first."
	var class_id: String = _world.class_of(peer_id)
	if not Rules.CLASSES.has(class_id):
		class_id = Rules.DEFAULT_CLASS
	var progress := _load_progress(peer_id, _world.key_of(peer_id))
	var stats: Dictionary = Rules.class_stats(class_id, progress["level"])
	fighters[peer_id] = {"class": class_id, "stats": stats, "hp": float(stats["life"]), "dead_ms": 0, "swing_ms": 0,
		"hurt_ms": 0, "key": progress["key"], "level": progress["level"], "xp": progress["xp"], "dirty": false,
		"saved_ms": 0}
	_realtime.send(peer_id, CHANNEL, {"op": "ready", "class": class_id, "level": progress["level"],
		"xp": progress["xp"], "next": Rules.xp_to_next(progress["level"], xp_base, xp_exponent), "life": stats["life"],
		"range": stats["range"], "interval": stats["interval"], "respawn": respawn_seconds,
		"safe": {"center": [safe_center.x, safe_center.y], "half_extent": safe_half_extent}})
	return true


func realtime_message(peer_id: int, _user: String, message: Dictionary) -> void:
	var fighter: Dictionary = fighters.get(peer_id, {})
	if fighter.is_empty():
		return
	match message.get("op", ""):
		"attack":
			var reason := attack(peer_id, message.get("target"), Time.get_ticks_msec())
			if not reason.is_empty():
				_realtime.send(peer_id, CHANNEL, {"op": "denied", "reason": reason})
		"respawn":
			respawn(peer_id, Time.get_ticks_msec())


func realtime_leave(peer_id: int, _user: String) -> void:
	if fighters.has(peer_id):
		_save(fighters[peer_id], Time.get_ticks_msec())
	fighters.erase(peer_id)
	for mob in mobs:
		if mob["target"] == peer_id:
			_give_up(mob)


func realtime_tick(delta: float) -> void:
	step(delta, Time.get_ticks_msec())
	_since_snapshot += delta
	if _since_snapshot >= snapshot_seconds:
		_since_snapshot = 0.0
		for peer_id in fighters:
			_realtime.send(peer_id, CHANNEL, snapshot_for(peer_id), false)


# --- rules in time ----------------------------------------------------------

## One player attack at server time `now_ms`. Returns "" when it was carried out, or why not.
func attack(peer_id: int, target: Variant, now_ms: int) -> String:
	var fighter: Dictionary = fighters.get(peer_id, {})
	if fighter.is_empty() or fighter["dead_ms"] != 0:
		return "dead"
	if typeof(target) not in [TYPE_INT, TYPE_FLOAT]:
		return "target"
	var mob: Dictionary = mob_by_id(int(target))
	if mob.is_empty() or mob["dead_ms"] != 0:
		return "target"
	var here: Variant = _world.position_of(peer_id)
	if here == null:
		return "target"
	if in_safe_zone(here):
		return "safe"
	if _flat(here, mob["p"]) > float(fighter["stats"]["range"]) + range_slack_m:
		return "range"
	if now_ms < int(fighter["swing_ms"]) - SWING_GRACE_MS:
		return "cooldown"
	fighter["swing_ms"] = now_ms + int(float(fighter["stats"]["interval"]) * 1000.0)
	var outcome: Dictionary = Rules.resolve(fighter["stats"], mob["kind"], rng)
	var dealt := minf(float(outcome["amount"]), float(mob["hp"]))
	mob["hp"] = maxf(float(mob["hp"]) - outcome["amount"], 0.0)
	if dealt > 0.0:
		mob["hurt_by"][peer_id] = float(mob["hurt_by"].get(peer_id, 0.0)) + dealt
	if mob["target"] == -1 and not mob["returning"]:
		mob["target"] = peer_id
	_announce_hit("p%d" % peer_id, "m%d" % mob["id"], outcome, mob["hp"], mob["kind"]["life"], mob["p"])
	if mob["hp"] <= 0.0:
		mob["dead_ms"] = now_ms
		mob["target"] = -1
		_broadcast_near(mob["p"], {"op": "die", "who": "m%d" % mob["id"]})
		_reward(mob)
	return ""


## Brings a dead player back at the spawn point once `respawn_seconds` have passed.
func respawn(peer_id: int, now_ms: int) -> bool:
	var fighter: Dictionary = fighters.get(peer_id, {})
	if fighter.is_empty() or fighter["dead_ms"] == 0 or now_ms - int(fighter["dead_ms"]) < respawn_seconds * 1000.0:
		return false
	fighter["dead_ms"] = 0
	fighter["hp"] = float(fighter["stats"]["life"])
	fighter["hurt_ms"] = 0
	_world.send_home(peer_id)
	_realtime.send(peer_id, CHANNEL, {"op": "respawned", "hp": fighter["stats"]["life"], "max": fighter["stats"]["life"]})
	return true


## Advances monsters and life regeneration by `delta` seconds, at server time `now_ms`.
func step(delta: float, now_ms: int) -> void:
	for peer_id in fighters.keys():
		if not _world.in_world(peer_id):
			realtime_leave(peer_id, "")
	for mob in mobs:
		_step_mob(mob, delta, now_ms)
	for fighter in fighters.values():
		if fighter["dirty"] and now_ms - int(fighter["saved_ms"]) >= save_seconds * 1000.0:
			_save(fighter, now_ms)
	for fighter in fighters.values():
		if fighter["dead_ms"] == 0 and now_ms - int(fighter["hurt_ms"]) >= regen_delay * 1000.0:
			var life := float(fighter["stats"]["life"])
			fighter["hp"] = minf(life, float(fighter["hp"]) + life * regen_per_second * delta)


func _step_mob(mob: Dictionary, delta: float, now_ms: int) -> void:
	var kind: Dictionary = mob["kind"]
	if mob["dead_ms"] != 0:
		if now_ms - int(mob["dead_ms"]) >= float(kind["respawn"]) * 1000.0:
			mob["dead_ms"] = 0
			_roll_spawn(mob)
			mob["p"] = mob["home"]
			mob["target"] = -1
			mob["returning"] = false
			mob["hurt_by"] = {}
		return
	if mob["target"] != -1 and not _can_chase(mob, int(mob["target"])):
		_give_up(mob)
	if mob["returning"]:
		mob["p"] = _toward(mob["p"], mob["home"], float(kind["speed"]) * delta)
		if _flat(mob["p"], mob["home"]) < 0.5:
			mob["returning"] = false
			mob["hp"] = float(kind["life"])
			mob["hurt_by"] = {}
		return
	if mob["target"] == -1:
		mob["target"] = _nearest_prey(mob)
		if mob["target"] == -1:
			return
	var prey: Dictionary = fighters[mob["target"]]
	var there: Vector3 = _world.position_of(mob["target"])
	var distance := _flat(mob["p"], there)
	if mob.k == "carrion":
		if not _carrion_contact(mob, there, distance, delta, now_ms):
			return
	elif distance > float(kind["range"]):
		mob["p"] = _toward(mob["p"], there, minf(float(kind["speed"]) * delta, distance - float(kind["range"]) * 0.8))
		return
	if mob.k != "carrion" and now_ms < int(mob["swing_ms"]):
		return
	if mob.k != "carrion":
		mob["swing_ms"] = now_ms + int(float(kind["interval"]) * 1000.0)
	var outcome: Dictionary = Rules.resolve(kind, prey["stats"], rng)
	prey["hp"] = maxf(float(prey["hp"]) - outcome["amount"], 0.0)
	if outcome["amount"] > 0:
		prey["hurt_ms"] = now_ms
	_announce_hit("m%d" % mob["id"], "p%d" % mob["target"], outcome, prey["hp"], prey["stats"]["life"], there)
	if prey["hp"] <= 0.0:
		prey["dead_ms"] = now_ms
		_broadcast_near(there, {"op": "die", "who": "p%d" % mob["target"]})
		_give_up(mob)


# Attacks lock their heading at windup. Never apply damage from a client event.
func _carrion_contact(mob: Dictionary, there: Vector3, gap: float, delta: float, now: int) -> bool:
	var action: Dictionary = mob.motion
	var reach := float(mob.kind.range)
	if not action.is_empty():
		var age := now - int(action.start)
		action.age = age
		if action.clip == "Pounce":
			var phase := clampf((age - 310.0) / 648.0, 0.0, 1.0)
			var next: Vector3 = action.origin.lerp(action.landing, phase)
			if in_safe_zone(next) or _flat(next, mob.home) > float(mob.kind.leash):
				_give_up(mob)
				return false
			mob.p = next
		if age >= int(action.contact) and not action.spent:
			action.spent = true
			var offset: Vector3 = there - mob.p
			offset.y = 0.0
			return offset.length() <= reach and offset.dot(action.forward) >= 0.0
		if age >= int(action.duration):
			mob.motion = {}
		return false

	var leap := gap > 2.2 and gap <= 3.65 and now >= int(mob.leap_ready)
	if now >= int(mob.swing_ms) and (leap or gap <= reach):
		var clip := "Pounce" if leap else ("Claw Swipe" if rng.randf() < 0.55 else "Bite")
		var facing := Vector3(there.x - mob.p.x, 0, there.z - mob.p.z).normalized()
		mob.motion = {"clip": clip, "start": now, "age": 0, "spent": false, "forward": facing,
			"origin": mob.p, "landing": _toward(mob.p, there, gap - 1.1),
			"contact": 958 if leap else (535 if clip == "Claw Swipe" else 510),
			"duration": 1350 if leap else (1050 if clip == "Claw Swipe" else 900)}
		mob.swing_ms = now + int(float(mob.kind.interval) * 1000.0)
		mob.pace = 0.0
		if leap:
			mob.leap_ready = now + 5500
		return false
	var remaining := maxf(0.0, gap - reach * 0.84)
	var desired := minf(float(mob.kind.speed), sqrt(14.0 * remaining))
	mob.pace = move_toward(float(mob.pace), desired, 9.0 * delta)
	mob.p = _toward(mob.p, there, minf(remaining, mob.pace * delta))
	return false


## True while `mob` may keep chasing `peer_id`: alive, in the world, outside the safe zone
## and with the monster inside its leash.
func _can_chase(mob: Dictionary, peer_id: int) -> bool:
	var prey: Dictionary = fighters.get(peer_id, {})
	var there: Variant = _world.position_of(peer_id)
	return not prey.is_empty() and prey["dead_ms"] == 0 and there != null and not in_safe_zone(there) \
		and _flat(mob["p"], mob["home"]) <= float(mob["kind"]["leash"])


## The nearest living player outside the safe zone within the monster's aggro radius, or -1.
func _nearest_prey(mob: Dictionary) -> int:
	var best := -1
	var best_distance := float(mob["kind"]["aggro"])
	for peer_id in fighters:
		if fighters[peer_id]["dead_ms"] != 0:
			continue
		var there: Variant = _world.position_of(peer_id)
		if there == null or in_safe_zone(there):
			continue
		var distance := _flat(mob["p"], there)
		if distance <= best_distance:
			best = peer_id
			best_distance = distance
	return best


func _give_up(mob: Dictionary) -> void:
	mob.motion = {}
	mob.pace = 0.0
	mob["target"] = -1
	mob["returning"] = _flat(mob["p"], mob["home"]) >= 0.5 or float(mob["hp"]) < float(mob["kind"]["life"])


# --- progression ------------------------------------------------------------

## Shares a dead monster's XP among the players who damaged it, by damage dealt.
func _reward(mob: Dictionary) -> void:
	var total := 0.0
	for peer_id in mob["hurt_by"]:
		total += float(mob["hurt_by"][peer_id])
	for peer_id in mob["hurt_by"]:
		var fighter: Dictionary = fighters.get(peer_id, {})
		if fighter.is_empty() or total <= 0.0:
			continue
		var full := Rules.kill_xp(fighter["level"], mob["kind"]["level"], mob["kind"]["tier"], kill_xp_share, xp_base, xp_exponent)
		var gain := int(round(full * float(mob["hurt_by"][peer_id]) / total))
		if full > 0.0:
			grant_xp(peer_id, maxi(gain, 1))
	mob["hurt_by"] = {}


## Adds `gain` XP to `peer_id`; on a new level, rescales its stats, refills its life and
## tells everyone nearby.
func grant_xp(peer_id: int, gain: int) -> void:
	var fighter: Dictionary = fighters.get(peer_id, {})
	if fighter.is_empty() or gain <= 0:
		return
	var before: int = fighter["level"]
	var result := Rules.add_xp(before, fighter["xp"], gain, xp_base, xp_exponent)
	fighter["level"] = result["level"]
	fighter["xp"] = result["xp"]
	fighter["dirty"] = true
	_realtime.send(peer_id, CHANNEL, {"op": "xp", "gain": gain, "level": fighter["level"], "xp": fighter["xp"],
		"next": Rules.xp_to_next(fighter["level"], xp_base, xp_exponent)})
	if fighter["level"] == before:
		return
	fighter["stats"] = Rules.class_stats(fighter["class"], fighter["level"])
	if fighter["dead_ms"] == 0:
		fighter["hp"] = float(fighter["stats"]["life"])
	var here: Variant = _world.position_of(peer_id)
	if here != null:
		_broadcast_near(here, {"op": "level", "who": "p%d" % peer_id, "level": fighter["level"],
			"hp": int(ceil(fighter["hp"])), "max": fighter["stats"]["life"]})


## The saved level and XP of the character `peer_id` plays. A character already fighting
## under another peer id (it rejoined before its old connection was dropped) hands its
## progress over, so nothing earned is lost to an older save.
func _load_progress(peer_id: int, key: String) -> Dictionary:
	var progress := {"key": key, "level": 1, "xp": 0}
	if key.is_empty():
		return progress
	for other_id in fighters.keys():
		if other_id != peer_id and fighters[other_id]["key"] == key:
			progress["level"] = fighters[other_id]["level"]
			progress["xp"] = fighters[other_id]["xp"]
			_save(fighters[other_id], 0)
			fighters.erase(other_id)
			return progress
	if _documents == null:
		return progress
	var saved: Variant = _documents.read_document(key, {})
	if saved is Dictionary:
		progress["level"] = clampi(int(Rules._number(saved.get("level"), 1.0)), 1, Rules.MAX_LEVEL)
		progress["xp"] = clampi(int(Rules._number(saved.get("xp"), 0.0)), 0,
			maxi(Rules.xp_to_next(progress["level"], xp_base, xp_exponent) - 1, 0))
	return progress


## Writes a fighter's level and XP when they changed. Kept dirty to retry when the write fails.
func _save(fighter: Dictionary, now_ms: int) -> void:
	if not fighter["dirty"] or _documents == null or str(fighter["key"]).is_empty():
		return
	fighter["saved_ms"] = now_ms
	if _documents.write_document(fighter["key"], {"level": fighter["level"], "xp": fighter["xp"]}):
		fighter["dirty"] = false

# --- views ------------------------------------------------------------------

## What `peer_id` sees: its own life, then nearby monsters and players, nearest first.
func snapshot_for(peer_id: int) -> Dictionary:
	var fighter: Dictionary = fighters[peer_id]
	var me := {"hp": int(ceil(fighter["hp"])), "max": fighter["stats"]["life"], "dead": fighter["dead_ms"] != 0,
		"lvl": fighter["level"]}
	var here: Variant = _world.position_of(peer_id)
	if here == null:
		return {"op": "snap", "me": me, "mobs": [], "players": []}
	var near: Array = []
	for mob in mobs:
		var distance := _flat(here, mob["p"])
		if mob["dead_ms"] == 0 and distance <= interest_radius:
			near.append([distance, mob])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var shown: Array = []
	for entry in near.slice(0, MAX_SNAPSHOT_MOBS):
		var mob: Dictionary = entry[1]
		shown.append({"id": mob["id"], "k": mob["k"], "n": mob["kind"]["name"], "p": _array(mob["p"]),
			"hp": int(ceil(mob["hp"])), "max": mob["kind"]["life"], "lvl": mob["kind"]["level"]})
		if mob.has("looks") and mob.looks.has(mob.k):
			shown.back()["look"] = mob.looks[mob.k]
		if mob.k == "carrion" and mob.target != -1:
			var row: Dictionary = shown.back()
			var focus: Variant = _world.position_of(mob.target)
			if focus != null:
				row["focus"] = _array(focus)
			if not mob.motion.is_empty():
				row["clip"] = mob.motion.clip
				row["age"] = mob.motion.age
				row["serial"] = mob.motion.start
				row["face"] = _array(mob.motion.forward)
	var others: Array = []
	for other_id in fighters:
		var there: Variant = _world.position_of(other_id)
		if other_id != peer_id and there != null and _flat(here, there) <= interest_radius:
			others.append([_flat(here, there), other_id])
	others.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var players: Array = []
	for entry in others.slice(0, MAX_SNAPSHOT_PLAYERS):
		var other: Dictionary = fighters[entry[1]]
		players.append({"id": entry[1], "hp": int(ceil(other["hp"])), "max": other["stats"]["life"], "lvl": other["level"]})
	return {"op": "snap", "me": me, "mobs": shown, "players": players}


func mob_by_id(id: int) -> Dictionary:
	return mobs[id - 1] if id >= 1 and id <= mobs.size() else {}


func in_safe_zone(position: Vector3) -> bool:
	return absf(position.x - safe_center.x) <= safe_half_extent and absf(position.z - safe_center.y) <= safe_half_extent


func _announce_hit(source: String, target: String, outcome: Dictionary, hp: float, life: int, where: Vector3) -> void:
	var crit := false
	var dodged := true
	for hit in outcome["hits"]:
		crit = crit or hit["crit"]
		dodged = dodged and hit["dodged"]
	_broadcast_near(where, {"op": "hit", "src": source, "dst": target, "amount": outcome["amount"], "crit": crit,
		"dodged": dodged, "hp": int(ceil(hp)), "max": life})


## Sends a reliable message to every fighter within interest_radius of `where`.
func _broadcast_near(where: Vector3, message: Dictionary) -> void:
	for peer_id in fighters:
		var there: Variant = _world.position_of(peer_id)
		if there != null and _flat(there, where) <= interest_radius:
			_realtime.send(peer_id, CHANNEL, message)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## `from` moved `step` metres toward `to` on the ground plane, never past it.
static func _toward(from: Vector3, to: Vector3, step: float) -> Vector3:
	var gap := Vector2(to.x - from.x, to.z - from.z)
	if step <= 0.0 or gap.length() < 0.0001:
		return from
	var moved := gap.limit_length(step)
	return Vector3(from.x + moved.x, from.y, from.z + moved.y)


static func _array(position: Vector3) -> Array:
	return [snappedf(position.x, 0.01), snappedf(position.y, 0.01), snappedf(position.z, 0.01)]
