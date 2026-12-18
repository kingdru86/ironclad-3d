extends RefCounted
## Combat: Critical Strikes, a sub-module of `combat`. Every hit that lands (from a player or a
## monster) rolls the attacker's `crit` chance, capped at MAX_CRIT; a critical hit deals
## the attacker's `crit_damage` times the damage, CRIT_MULTIPLIER when it has none
## (docs/design-reference/BALANCE.md). Stores nothing.
##
## Switched off, no hit is critical and every "hit" message reports crit false.

const MAX_CRIT: float = 0.75
const CRIT_MULTIPLIER: float = 1.5
## `crit_damage` (a stat row, 1.0 to MAX_CRIT_DAMAGE) replaces CRIT_MULTIPLIER when a stat block has it.
const MAX_CRIT_DAMAGE: float = 5.0

var _core: Object
var _id: String = ""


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


## Hook for the parent: rolls one landed hit for a critical strike. Reads `attacker["crit"]`
## (a chance from 0 to 1) and may raise `hit["amount"]` and set `hit["crit"]`.
func combat_modify_hit(attacker: Dictionary, _defender: Dictionary, hit: Dictionary, rng: RandomNumberGenerator) -> void:
	if rng.randf() < minf(float(attacker.get("crit", 0.0)), MAX_CRIT):
		hit["amount"] = float(hit["amount"]) * clampf(float(attacker.get("crit_damage", CRIT_MULTIPLIER)), 1.0, MAX_CRIT_DAMAGE)
		hit["crit"] = true
