extends RefCounted
## Combat: Statuses, a sub-module of `combat`. The seven timed effects of the original IRONCLAD,
## kept as plain rows of seconds left on the stats of whoever is afflicted (a player's stat block, a
## monster's own copy of its kind), so other parts read them like any stat:
##   vulnerable  +20% damage taken (combat-damage reads the row)
##   burning     fire damage over time              (damage per second given when applied)
##   chilled     movement x0.75
##   shocked     damage dealt x0.85
##   poisoned    poison damage over time            (damage per second given when applied)
##   corrupted   -35% healing: heals you get are cut to 65% (every heal goes through the parent's heal_player)
##   staggered   cannot move
## Applying a status again keeps the longer time left (and, for damage over time, the stronger damage). Damage over time ignores
## armor and resistance, is soaked by shields on players, and a monster it kills is credited to the
## source player (so rewards split as for any other damage). `purge` removes harmful statuses.
## Movement of players belongs to the world module: this part slows monsters only. The snapshot
## lists each creature's statuses ("st"). A player's statuses end if their stat block is rebuilt (a level-up).
##
## Switched off, nothing is afflicted.

const DURATIONS := {"vulnerable": 3.0, "burning": 4.0, "chilled": 3.0, "shocked": 3.0, "poisoned": 5.0,
	"corrupted": 4.0, "staggered": 1.25}
## Statuses that hurt over time, and the damage type each deals.
const DAMAGE_OVER_TIME := {"burning": "fire", "poisoned": "poison"}
## Statuses that hold or slow a mover; Phase Drive purges these.
const CONTROL := ["chilled", "staggered"]
const SHOCKED_DAMAGE: float = 0.85
const CHILLED_SPEED: float = 0.75
const CORRUPTED_HEALING: float = 0.65
const MAX_SECONDS: float = 60.0
const MAX_DOT: float = 100000.0

var _core: Object
var _id: String = ""
var _last_ms: int = 0


func module_start(context: Dictionary) -> Variant:
	_core = context["services"].get_service("combat.core")
	if _core == null:
		return "the combat module is not running"
	_id = str(context["id"])
	_core.call("add_part", _id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _core != null:
		_core.call("remove_part", _id)
	_core = null


## Afflicts the stat dictionary `target` with `status` for `seconds` (the status's usual time when
## 0 or less). `dot` is the damage per second for burning and poisoned; `source` is the player to
## credit when a monster dies of it (-1 for none). Returns false for an unknown status.
static func apply(target: Dictionary, status: String, seconds: float = 0.0, dot: float = 0.0, source: int = -1) -> bool:
	if not DURATIONS.has(status) or not is_finite(seconds) or not is_finite(dot):
		return false
	var time: float = clampf(seconds if seconds > 0.0 else float(DURATIONS[status]), 0.0, MAX_SECONDS)
	target[status] = maxf(float(target.get(status, 0.0)), time)
	if DAMAGE_OVER_TIME.has(status):
		var table: Dictionary = target.get("status_dot", {})
		var credit: Dictionary = target.get("status_source", {})
		var strength: float = clampf(dot, 0.0, MAX_DOT)
		if not table.has(status) or strength >= float(table[status]):
			table[status] = strength
			credit[status] = source
		target["status_dot"] = table
		target["status_source"] = credit
	return true


## Removes up to `count` harmful statuses (the ones with most time left first). Returns how many.
static func purge(target: Dictionary, count: int = 1) -> int:
	var removed: int = 0
	while removed < count:
		var worst: String = ""
		for status: String in DURATIONS:
			if float(target.get(status, 0.0)) > float(target.get(worst, 0.0)):
				worst = status
		if worst.is_empty():
			break
		clear(target, worst)
		removed += 1
	return removed


## Removes the control statuses (chilled and staggered). Returns how many.
static func purge_control(target: Dictionary) -> int:
	var removed: int = 0
	for status: String in CONTROL:
		if float(target.get(status, 0.0)) > 0.0:
			clear(target, status)
			removed += 1
	return removed


## Removes one status.
static func clear(target: Dictionary, status: String) -> void:
	target.erase(status)
	for table: String in ["status_dot", "status_source"]:
		if target.has(table):
			target[table].erase(status)


## Afflicts a player. Returns false for an unknown player or status.
func afflict_player(peer_id: int, status: String, seconds: float = 0.0, dot: float = 0.0, source: int = -1) -> bool:
	var fighter: Dictionary = _core.get("fighters").get(peer_id, {})
	return not fighter.is_empty() and apply(fighter["stats"], status, seconds, dot, source)


## Afflicts a monster by id. Returns false for an unknown or dead monster, or status.
func afflict_mob(mob_id: int, status: String, seconds: float = 0.0, dot: float = 0.0, source: int = -1) -> bool:
	var mob: Dictionary = _core.call("mob_by_id", mob_id)
	return not mob.is_empty() and mob["dead_ms"] == 0 and apply(mob["kind"], status, seconds, dot, source)


## Hook for the parent: a shocked attacker deals less.
func combat_modify_hit(attacker: Dictionary, _defender: Dictionary, hit: Dictionary, _rng: RandomNumberGenerator) -> void:
	if float(attacker.get("shocked", 0.0)) > 0.0:
		hit["amount"] = float(hit["amount"]) * SHOCKED_DAMAGE


## The statuses on `stats` with their seconds left, to one decimal: {"burning": 2.5, ...}.
static func active(stats: Dictionary) -> Dictionary:
	var shown: Dictionary = {}
	for status: String in DURATIONS:
		if float(stats.get(status, 0.0)) > 0.0:
			shown[status] = snappedf(float(stats[status]), 0.1)
	return shown


## Hook for the parent: the snapshot lists the player's statuses ("st").
func combat_snapshot_me(fighter: Dictionary) -> Dictionary:
	return {"st": active(fighter["stats"])}


## Hook for the parent: and each monster's.
func combat_snapshot_mob(mob: Dictionary) -> Dictionary:
	return {"st": active(mob["kind"])}


## Hook for the parent: a corrupted player is healed for less.
func combat_healing_scale(fighter: Dictionary) -> float:
	return CORRUPTED_HEALING if float(fighter["stats"].get("corrupted", 0.0)) > 0.0 else 1.0


## Hook for the parent: staggered monsters stand still and chilled ones are slower.
func combat_speed_scale(kind: Dictionary) -> float:
	if float(kind.get("staggered", 0.0)) > 0.0:
		return 0.0
	return CHILLED_SPEED if float(kind.get("chilled", 0.0)) > 0.0 else 1.0


## Hook for the parent: time passes and damage over time lands.
func combat_tick(now_ms: int) -> void:
	var seconds: float = clampf(float(now_ms - _last_ms) / 1000.0, 0.0, 1.0) if _last_ms > 0 else 0.0
	_last_ms = now_ms
	if seconds <= 0.0:
		return
	var fighters: Dictionary = _core.get("fighters")
	for peer_id: int in fighters.keys():
		var fighter: Dictionary = fighters[peer_id]
		if fighter["dead_ms"] != 0:
			continue
		var hurt: float = _advance(fighter["stats"], seconds)
		if hurt > 0.0:
			var taken: float = float(_core.call("absorb_damage", fighter, hurt))
			if taken > 0.0:
				fighter["hp"] = maxf(float(fighter["hp"]) - taken, 0.0)
				fighter["hurt_ms"] = now_ms
				_core.call("kill_player", peer_id, now_ms)
	for mob: Dictionary in _core.get("mobs"):
		if mob["dead_ms"] != 0:
			continue
		var hurt: float = _advance(mob["kind"], seconds)
		if hurt > 0.0:
			var credited: int = int(mob["kind"].get("status_last_source", -1))
			mob["hp"] = maxf(float(mob["hp"]) - hurt, 0.0)
			if credited != -1:
				mob["last_hit_by"] = credited
				mob["hurt_by"][credited] = float(mob["hurt_by"].get(credited, 0.0)) + hurt
			_core.call("kill_mob", mob, now_ms)


## Counts `seconds` off every status on `stats` and returns the damage over time done meanwhile.
## Leaves the source of the last damage in `status_last_source` for monsters.
func _advance(stats: Dictionary, seconds: float) -> float:
	var hurt: float = 0.0
	for status: String in DURATIONS:
		var left: float = float(stats.get(status, 0.0))
		if left <= 0.0:
			continue
		var live: float = minf(left, seconds)
		if DAMAGE_OVER_TIME.has(status):
			hurt += float(stats.get("status_dot", {}).get(status, 0.0)) * live
			stats["status_last_source"] = int(stats.get("status_source", {}).get(status, -1))
		if left - seconds <= 0.0:
			clear(stats, status)
		else:
			stats[status] = left - seconds
	return hurt
