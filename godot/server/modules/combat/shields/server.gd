extends RefCounted
## Combat: Shields, a sub-module of `combat`. Two layers that soak monster damage before life, as
## in Diablo 4:
##   Barrier  absorbs damage first and then fades by BARRIER_DECAY of the player's maximum life
##            each second.
##   Fortify  raises how much a player can take: it soaks damage after Barrier, and while it is at
##            least as large as current life all damage is cut by FORTIFIED_REDUCTION. It does not
##            fade, and can never exceed maximum life.
## Skills and gear will call `grant_barrier` and `grant_fortify`; nothing grants either yet. The
## snapshot carries both amounts. Stores nothing: both reset when a player joins.
##
## Switched off, all damage goes straight to life.

const BARRIER_DECAY: float = 0.1
const FORTIFIED_REDUCTION: float = 0.1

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


## Adds Barrier to a player (no cap beyond maximum life). Returns false for an unknown player.
func grant_barrier(peer_id: int, amount: float) -> bool:
	var fighter: Dictionary = _core.get("fighters").get(peer_id, {})
	if fighter.is_empty() or not is_finite(amount) or amount <= 0.0:
		return false
	fighter["barrier"] = minf(float(fighter.get("barrier", 0.0)) + amount, float(fighter["stats"]["life"]))
	return true


## Adds Fortify to a player, never above maximum life. Returns false for an unknown player.
func grant_fortify(peer_id: int, amount: float) -> bool:
	var fighter: Dictionary = _core.get("fighters").get(peer_id, {})
	if fighter.is_empty() or not is_finite(amount) or amount <= 0.0:
		return false
	fighter["fortify"] = minf(float(fighter.get("fortify", 0.0)) + amount, float(fighter["stats"]["life"]))
	return true


## Hook for the parent: a joining player starts with no shields.
func combat_fighter_joining(_peer_id: int, fighter: Dictionary) -> void:
	fighter["barrier"] = 0.0
	fighter["fortify"] = 0.0


## Hook for the parent: what is left of `amount` after Barrier, the fortified reduction and Fortify.
func combat_absorb(fighter: Dictionary, amount: float) -> float:
	var barrier: float = float(fighter.get("barrier", 0.0))
	var soaked: float = minf(barrier, amount)
	fighter["barrier"] = barrier - soaked
	amount -= soaked
	var fortify: float = float(fighter.get("fortify", 0.0))
	if fortify > 0.0 and fortify >= float(fighter["hp"]):
		amount *= 1.0 - FORTIFIED_REDUCTION
	soaked = minf(fortify, amount)
	fighter["fortify"] = fortify - soaked
	return amount - soaked


## Hook for the parent: the snapshot tells the player their shields ("barrier", "fortify").
func combat_snapshot_me(fighter: Dictionary) -> Dictionary:
	return {"barrier": int(ceil(float(fighter.get("barrier", 0.0)))), "fortify": int(ceil(float(fighter.get("fortify", 0.0))))}


## Hook for the parent: Barrier fades.
func combat_tick(now_ms: int) -> void:
	var seconds: float = clampf(float(now_ms - _last_ms) / 1000.0, 0.0, 1.0) if _last_ms > 0 else 0.0
	_last_ms = now_ms
	if seconds <= 0.0:
		return
	for fighter: Dictionary in _core.get("fighters").values():
		var barrier: float = float(fighter.get("barrier", 0.0))
		if barrier > 0.0:
			fighter["barrier"] = maxf(barrier - float(fighter["stats"]["life"]) * BARRIER_DECAY * seconds, 0.0)
