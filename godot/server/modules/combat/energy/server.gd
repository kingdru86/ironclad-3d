extends RefCounted
## Combat: Energy, a sub-module of `combat`. The resource every swing spends, with the original
## IRONCLAD numbers:
##   energy             maximum, BASE_MAX unless the stat block says otherwise
##   regen              energy per second (combat-attributes writes 20 plus 0.2 a Willpower point)
##   resource_generation  multiplies regeneration by (1 + value)
##   energy_cost        what one swing costs (weapon rows: 8, 22 or 24), BASE_COST by default
##   cost_reduction     cuts the cost by up to MAX_REDUCTION, and a swing never costs less than 1
## A swing with too little Energy is refused with the reason "energy". The Mana Potion restores
## POTION_ENERGY at once and POTION_PER_SECOND a second for POTION_SECONDS more, as the Heal Potion does
## for life; drinking again restarts the time. A new player starts full; a dead player neither
## regenerates nor can use a Cell. Clients are told the maximum when they join.
##
## MP is for spells: with `swings_cost_mana` false (the default) basic attacks are free, and
## regeneration is multiplied by `regen_scale` (0.15 by default: 3 a second, plus 0.03 a Willpower
## point), so a few casts empty it. With `swings_cost_mana` true and `regen_scale` 1 it behaves
## as the original IRONCLAD energy did.
##
## Switched off, swings and spells cost nothing.

const BASE_MAX: float = 100.0
const BASE_REGEN: float = 20.0
const BASE_COST: float = 8.0
const MAX_REDUCTION: float = 0.5
const MAX_ENERGY: float = 100000.0
const POTION_ENERGY: float = 60.0
const POTION_PER_SECOND: float = 0.4
const POTION_SECONDS: float = 10.0

var swings_cost_mana := false
var regen_scale := 0.15
var _core: Object
var _id: String = ""
var _last_ms: int = 0


func module_start(context: Dictionary) -> Variant:
	_core = context["services"].get_service("combat.core")
	if _core == null:
		return "the combat module is not running"
	var config: Dictionary = context.get("config", {})
	swings_cost_mana = config.get("swings_cost_mana", swings_cost_mana) == true
	var scale: Variant = config.get("regen_scale", regen_scale)
	if typeof(scale) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(scale)):
		regen_scale = clampf(float(scale), 0.0, 10.0)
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


## Uses a Mana Potion for a player: 60 Energy now and 0.4 a second for 10 seconds. Returns false for an
## unknown or dead player.
func use_mana_potion(peer_id: int) -> bool:
	var fighter: Dictionary = _core.get("fighters").get(peer_id, {})
	if fighter.is_empty() or not restore(peer_id, POTION_ENERGY):
		return false
	fighter["potion_left"] = POTION_SECONDS
	return true


## Hook for the parent: a joining player starts with full Energy.
func combat_fighter_joining(_peer_id: int, fighter: Dictionary) -> void:
	fighter["energy"] = BASE_MAX


## Hook for the parent: the maximum goes to the client, and a new player is topped up to it.
func combat_ready_fields(fighter: Dictionary) -> Dictionary:
	fighter["energy"] = max_of(fighter["stats"])
	return {"energy": fighter["energy"]}


## Hook for the parent: the snapshot tells the player their Energy ("en", "enmax").
func combat_snapshot_me(fighter: Dictionary) -> Dictionary:
	return {"en": int(floor(float(fighter.get("energy", 0.0)))), "enmax": int(max_of(fighter["stats"]))}


## Hook for the parent: spends the cost of a swing, or refuses it (free unless swings cost mana).
func combat_before_attack(_peer_id: int, fighter: Dictionary) -> String:
	if not swings_cost_mana:
		return ""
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
	var fighters: Dictionary = _core.get("fighters")
	for peer_id: int in fighters.keys():
		var fighter: Dictionary = fighters[peer_id]
		if fighter["dead_ms"] != 0:
			fighter.erase("potion_left")
			continue
		var stats: Dictionary = fighter["stats"]
		var rate: float = clampf(float(stats.get("regen", BASE_REGEN)), 0.0, MAX_ENERGY)
		rate *= clampf(1.0 + float(stats.get("resource_generation", 0.0)), 0.0, 10.0) * regen_scale
		fighter["energy"] = minf(float(fighter.get("energy", 0.0)) + rate * seconds, max_of(stats))
		var left: float = float(fighter.get("potion_left", 0.0))
		if left > 0.0:
			restore(peer_id, POTION_PER_SECOND * minf(left, seconds))
			if left - seconds <= 0.0:
				fighter.erase("potion_left")
			else:
				fighter["potion_left"] = left - seconds
