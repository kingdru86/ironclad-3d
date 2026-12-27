extends RefCounted
## Combat: Town Guards, a sub-module of `combat`. Hired guards keep the peace inside the walls
## (the parent's safe zone), where no one may fight: no player against monster, and no player
## against player.
##
## Rules:
##   - Guards stand at their posts (`posts`, [x, z] each). They are level 140 at the most a
##     level-140 guard can be (`guard`), so players cannot kill them easily, and give no XP or
##     loot (`no_reward`). A guard that falls comes back after its respawn time.
##   - A player whose attack is refused for being in town (reason "safe") is warned `warnings`
##     times; the next try makes them an outlaw for `outlaw_seconds`. Guards hunt outlaws
##     anywhere inside the walls and up to `watch_m` beyond them, until the time runs out or
##     the outlaw dies.
##   - Monsters inside the walls or within `watch_m` of them are attacked on sight.
##   - Each guard deals with offenders within `sight_m` of its post, nearest first, and walks
##     back to its post when there are none.
## It stores nothing: warnings and outlaw marks last until the server restarts.
## Clients are told with {"op": "warning", "text"} on the combat channel.

const Rules := preload("res://modules/combat/rules.gd")
const KIND := "town_guard"

var posts: Array = []
var guard: Dictionary = {}
var warnings := 1
var outlaw_seconds := 60.0
const TRY_GAP_MS := 2000
var watch_m := 10.0
var sight_m := 90.0
## peer id -> {"tries": int, "since_ms": int, "outlaw_until_ms": int}
var marks: Dictionary = {}
var _core: Object
var _id := ""


func module_start(context: Dictionary) -> Variant:
	_core = context["services"].get_service("combat.core")
	if _core == null:
		return "the combat module is not running"
	var config: Dictionary = context["config"]
	posts.clear()
	for post: Variant in config.get("posts", []) if typeof(config.get("posts")) == TYPE_ARRAY else []:
		if typeof(post) == TYPE_ARRAY and post.size() == 2 and Rules._numbers(post):
			posts.append(Vector3(float(post[0]), 0.1, float(post[1])))
	guard = config.get("guard", {}) if config.get("guard") is Dictionary else {}
	if Rules.monster_kind(guard).is_empty():
		return "the guard's stats are invalid"
	warnings = clampi(int(Rules._number(config.get("warnings"), 1.0)), 0, 10)
	outlaw_seconds = clampf(Rules._number(config.get("outlaw_seconds"), 60.0), 5.0, 3600.0)
	watch_m = clampf(Rules._number(config.get("watch_m"), 10.0), 0.0, 100.0)
	sight_m = clampf(Rules._number(config.get("sight_m"), 90.0), 5.0, 1000.0)
	_id = str(context["id"])
	_core.call("add_part", _id, self)
	var kind := guard.duplicate()
	kind["no_reward"] = true
	for post: Vector3 in posts:
		_core.call("add_mob", _id, KIND, kind, post)
	return true


func module_stop(_context: Dictionary) -> void:
	if _core != null:
		_core.call("remove_mobs", _id)
		_core.call("remove_part", _id)
	_core = null
	marks.clear()


## True while `peer_id` is an outlaw at server time `now_ms`.
func is_outlaw(peer_id: int, now_ms: int) -> bool:
	return now_ms < int(marks.get(peer_id, {}).get("outlaw_until_ms", 0))


# --- hooks ----------------------------------------------------------------------

## A refused attack: fighting in town earns a warning, then the guards.
## Aiming at a guard is never an offence (they are not to be fought), and repeated presses
## within TRY_GAP_MS count once, so only a deliberate fight in town makes an outlaw.
func combat_attack_refused(peer_id: int, _fighter: Dictionary, reason: String, target: Variant) -> void:
	if reason != "safe":
		return
	var now := Time.get_ticks_msec()
	if _is_guard(target):
		_core.call("send", peer_id, {"op": "warning", "text": "The guards keep the peace here. They can't be attacked."})
		return
	var mark: Dictionary = marks.get(peer_id, {"tries": 0, "since_ms": now, "outlaw_until_ms": 0, "last_ms": -TRY_GAP_MS})
	if now - int(mark["since_ms"]) > int(outlaw_seconds * 1000.0):
		mark = {"tries": 0, "since_ms": now, "outlaw_until_ms": 0, "last_ms": -TRY_GAP_MS}  # an old warning is forgiven
	if now - int(mark.get("last_ms", -TRY_GAP_MS)) < TRY_GAP_MS:
		return
	mark["last_ms"] = now
	mark["tries"] = int(mark["tries"]) + 1
	marks[peer_id] = mark
	if int(mark["tries"]) <= warnings:
		_core.call("send", peer_id, {"op": "warning", "text": "No fighting inside the city walls. The guards are watching."})
	elif not is_outlaw(peer_id, now):
		mark["outlaw_until_ms"] = now + int(outlaw_seconds * 1000.0)
		_core.call("send", peer_id, {"op": "warning", "text": "You broke the peace. The guards are coming for you!"})


## True when `target` (a monster id) is one of the guards.
func _is_guard(target: Variant) -> bool:
	if typeof(target) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	var mob: Variant = _core.call("mob_by_id", int(target))
	return mob is Dictionary and str(mob.get("owner", "")) == _id


## An outlaw who dies has paid; their mark is cleared.
func combat_player_killed(peer_id: int, _where: Variant) -> void:
	marks.erase(peer_id)


func combat_fighter_leaving(peer_id: int, _fighter: Dictionary) -> void:
	marks.erase(peer_id)


## Runs the guards; every other monster is the parent's.
func combat_mob_step(mob: Dictionary, delta: float, now_ms: int) -> bool:
	if str(mob.get("owner", "")) != _id or mob["dead_ms"] != 0:
		return false  # the parent brings fallen guards back at their post
	mob["target"] = -1
	var foe: Dictionary = _foe_for(mob, now_ms)
	if foe.is_empty():
		_walk(mob, mob["home"], delta)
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


# --- choosing and moving ------------------------------------------------------------

## The nearest offender this guard deals with: {"peer" or "mob", "at": Vector3}, or {}.
func _foe_for(mob: Dictionary, now_ms: int) -> Dictionary:
	var best := {}
	var best_gap := INF
	var post: Vector3 = mob["home"]
	var fighters: Dictionary = _core.get("fighters")
	for peer_id: int in fighters:
		if fighters[peer_id]["dead_ms"] != 0 or not is_outlaw(peer_id, now_ms):
			continue
		var there: Variant = _core.call("player_position", peer_id)
		if there == null or not _watched(there) or _flat(post, there) > sight_m:
			continue
		var gap := _flat(mob["p"], there)
		if gap < best_gap:
			best = {"peer": peer_id, "at": there}
			best_gap = gap
	for other: Dictionary in _core.get("mobs"):
		if str(other.get("owner", "")) == _id or other["dead_ms"] != 0 or not _watched(other["p"]) or _flat(post, other["p"]) > sight_m:
			continue
		var gap := _flat(mob["p"], other["p"])
		if gap < best_gap:
			best = {"mob": other, "at": other["p"]}
			best_gap = gap
	return best


## Inside the walls, or within `watch_m` of them.
func _watched(at: Vector3) -> bool:
	var center: Vector2 = _core.get("safe_center")
	var half := float(_core.get("safe_half_extent")) + watch_m
	return absf(at.x - center.x) <= half and absf(at.z - center.y) <= half


func _walk(mob: Dictionary, to: Vector3, delta: float, most := INF) -> void:
	var gap := _flat(mob["p"], to)
	if gap < 0.05:
		return
	var step := minf(minf(float(mob["kind"]["speed"]) * delta, gap), most)
	mob["p"] = mob["p"] + Vector3(to.x - mob["p"].x, 0.0, to.z - mob["p"].z) * (step / gap)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
