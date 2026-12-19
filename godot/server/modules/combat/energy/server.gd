extends RefCounted
## Combat: Energy, a sub-module of `combat`. The resource every swing spends, with the original
## IRONCLAD numbers:
##   energy             maximum, BASE_MAX unless the stat block says otherwise
##   regen              energy per second (combat-attributes writes 20 plus 0.2 a Willpower point)
##   resource_generation  multiplies regeneration by (1 + value)
##   energy_cost        what one swing costs (weapon rows: 8, 22 or 24), BASE_COST by default
##   cost_reduction     cuts the cost by up to MAX_REDUCTION, and a swing never costs less than 1
## A swing with too little Energy is refused with the reason "energy". The Energy Cell restores
## CELL_BASE plus CELL_PER_INTELLIGENCE a point. A new player starts full; a dead player neither
## regenerates nor can use a Cell. Clients are told the maximum when they join.
##
## Switched off, swings cost nothing.

const BASE_MAX: float = 100.0
const BASE_REGEN: float = 20.0
const BASE_COST: float = 8.0
const MAX_REDUCTION: float = 0.5
const MAX_ENERGY: float = 100000.0
const CELL_BASE: float = 60.0
const CELL_PER_INTELLIGENCE: float = 0.4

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


## The most Energy this stat block can hold.
static func max_of(stats: Dictionary) -> float:
	return clampf(float(stats.get("energy", BASE_MAX)), 1.0, MAX_ENERGY)


## What one swing costs this stat block.
static func cost_of(stats: Dictionary) -> float:
	var base: float = clampf(float(stats.get("energy_cost", BASE_COST)), 0.0, MAX_ENERGY)
	var cut: float = clampf(float(stats.get("cost_reduction", 0.0)), 0.0, MAX_REDUCTION)
	return maxf(base * (1.0 - cut), 1.0)


## Adds Energy to a living player, never above maximum. Returns false for an unknown or dead player.
func restore(peer_id: int, amount: float) -> bool:
	var fighter: Dictionary = _core.get("fighters").get(peer_id, {})
	if fighter.is_empty() or fighter["dead_ms"] != 0 or not is_finite(amount) or amount <= 0.0:
		return false
	fighter["energy"] = minf(float(fighter.get("energy", 0.0)) + amount, max_of(fighter["stats"]))
	return true


## Uses an Energy Cell for a player: 60 plus 0.4 a point of Intelligence.
func use_energy_cell(peer_id: int) -> bool:
	var fighter: Dictionary = _core.get("fighters").get(peer_id, {})
	if fighter.is_empty():
		return false
	var intelligence: float = float(fighter.get("attributes", {}).get("intelligence", 0.0))
	return restore(peer_id, CELL_BASE + intelligence * CELL_PER_INTELLIGENCE)


## Hook for the parent: a joining player starts with full Energy.
func combat_fighter_joining(_peer_id: int, fighter: Dictionary) -> void:
	fighter["energy"] = BASE_MAX


## Hook for the parent: the maximum goes to the client, and a new player is topped up to it.
func combat_ready_fields(fighter: Dictionary) -> Dictionary:
	fighter["energy"] = max_of(fighter["stats"])
	return {"energy": fighter["energy"]}


## Hook for the parent: spends the cost of a swing, or refuses it.
func combat_before_attack(_peer_id: int, fighter: Dictionary) -> String:
	var cost: float = cost_of(fighter["stats"])
	var energy: float = float(fighter.get("energy", 0.0))
	if energy < cost:
		return "energy"
	fighter["energy"] = energy - cost
	return ""


## Hook for the parent: living players regenerate.
func combat_tick(now_ms: int) -> void:
	var seconds: float = clampf(float(now_ms - _last_ms) / 1000.0, 0.0, 1.0) if _last_ms > 0 else 0.0
	_last_ms = now_ms
	if seconds <= 0.0:
		return
	for fighter: Dictionary in _core.get("fighters").values():
		if fighter["dead_ms"] != 0:
			continue
		var stats: Dictionary = fighter["stats"]
		var rate: float = clampf(float(stats.get("regen", BASE_REGEN)), 0.0, MAX_ENERGY)
		rate *= clampf(1.0 + float(stats.get("resource_generation", 0.0)), 0.0, 10.0)
		fighter["energy"] = minf(float(fighter.get("energy", 0.0)) + rate * seconds, max_of(stats))
