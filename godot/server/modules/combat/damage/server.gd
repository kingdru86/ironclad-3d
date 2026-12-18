extends RefCounted
## Combat: Damage Buckets, a sub-module of `combat`. Diablo 4 style multipliers: bonuses inside
## one bucket add together, separate buckets multiply. Each landed hit goes through:
##   Overpower  the attacker's `overpower` chance (0 to MAX_OVERPOWER) multiplies the hit by
##              1 + `overpower_damage` (default OVERPOWER_DAMAGE, capped at MAX_OVERPOWER_DAMAGE)
##   Vulnerable a defender whose `vulnerable` is above 0 takes 1 + VULNERABLE_BONUS
##   Realm power the attacker's `power[realm]` (0 to MAX_REALM_POWER) multiplies hits of that realm
## Lucky hit: every landed hit also rolls the attacker's `lucky_hit_chance` (0 to 1) and sets
## `hit["lucky"]`, which `Rules.resolve` reports for effect parts (life on hit, energy, procs).
## It changes no damage itself; nothing consumes it yet, so effects arrive with skills and gear.
## Critical strikes are their own part (combat-critical); every bucket is a separate multiplier,
## so they stack with it. Stores nothing, and nothing sets `vulnerable` yet (skills will).
##
## Switched off, a hit is the roll, mitigation and any critical, and nothing more.

const MAX_OVERPOWER: float = 0.5
const OVERPOWER_DAMAGE: float = 0.5
const MAX_OVERPOWER_DAMAGE: float = 5.0
const VULNERABLE_BONUS: float = 0.2
const MAX_REALM_POWER: float = 3.0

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


## Hook for the parent: applies the three buckets to one landed hit and rolls its lucky hit.
func combat_modify_hit(attacker: Dictionary, defender: Dictionary, hit: Dictionary, rng: RandomNumberGenerator) -> void:
	var chance: float = minf(float(attacker.get("overpower", 0.0)), MAX_OVERPOWER)
	if chance > 0.0 and rng.randf() < chance:
		hit["amount"] = float(hit["amount"]) * (1.0 + clampf(float(attacker.get("overpower_damage", OVERPOWER_DAMAGE)), 0.0, MAX_OVERPOWER_DAMAGE))
	if float(defender.get("vulnerable", 0.0)) > 0.0:
		hit["amount"] = float(hit["amount"]) * (1.0 + VULNERABLE_BONUS)
	var lucky: float = clampf(float(attacker.get("lucky_hit_chance", 0.0)), 0.0, 1.0)
	if lucky > 0.0 and rng.randf() < lucky:
		hit["lucky"] = true
	var power: Variant = attacker.get("power", {})
	if power is Dictionary:
		var bonus: float = clampf(float(power.get(str(hit.get("type", "")), 0.0)), 0.0, MAX_REALM_POWER)
		hit["amount"] = float(hit["amount"]) * (1.0 + bonus)
