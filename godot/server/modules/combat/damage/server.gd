extends RefCounted
## Combat: Damage, a sub-module of `combat`. The original IRONCLAD hit rules beyond a plain roll
## and critical strike (docs/design-reference/BALANCE.md and the original combat code):
##   Overpower  `overpower` is a chance (3% from combat-attributes); an overpower hit adds
##              4% of the attacker's maximum life x `overpower_power`, mitigated like the rest
##   Vulnerable a target whose `vulnerable` is above 0 takes the attacker's `vulnerable_multiplier`
##              (1.2 unless gear raises it, capped at MAX_VULNERABLE)
##   Realm power the attacker's `power[type]` (0 to MAX_REALM_POWER) multiplies hits of that damage type
##   Lucky hit  every landed hit rolls min(1, 10% x (1 + `lucky_hit_bonus`)) and is flagged `lucky`,
##              which `Rules.resolve` reports; combat-vitality turns it into Lucky Repair
## Critical strikes are their own part (combat-critical). Add this part after it so overpower is
## not multiplied by a critical, as in the original. Stores nothing.
##
## Switched off, a hit is the roll, mitigation and any critical, and nothing more.

const OVERPOWER_LIFE_SHARE: float = 0.04
const MAX_VULNERABLE: float = 5.0
const DEFAULT_VULNERABLE: float = 1.2
const MAX_REALM_POWER: float = 3.0
const LUCKY_BASE_CHANCE: float = 0.1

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


## Hook for the parent: overpower, vulnerable, realm power and the lucky roll for one landed hit.
func combat_modify_hit(attacker: Dictionary, defender: Dictionary, hit: Dictionary, rng: RandomNumberGenerator) -> void:
	if float(defender.get("vulnerable", 0.0)) > 0.0:
		hit["amount"] = float(hit["amount"]) * clampf(float(attacker.get("vulnerable_multiplier", DEFAULT_VULNERABLE)), 1.0, MAX_VULNERABLE)
	var power: Variant = attacker.get("power", {})
	if power is Dictionary:
		hit["amount"] = float(hit["amount"]) * (1.0 + clampf(float(power.get(str(hit.get("type", "")), 0.0)), 0.0, MAX_REALM_POWER))
	var chance: float = clampf(float(attacker.get("overpower", 0.0)), 0.0, 1.0)
	if chance > 0.0 and rng.randf() < chance:
		hit["amount"] = float(hit["amount"]) + float(attacker.get("life", 0)) * OVERPOWER_LIFE_SHARE \
			* maxf(float(attacker.get("overpower_power", 1.0)), 0.0) * float(hit.get("reduce", 1.0))
		hit["overpower"] = true
	var lucky: float = minf(LUCKY_BASE_CHANCE * (1.0 + clampf(float(attacker.get("lucky_hit_bonus", 0.0)), 0.0, 1.0)), 1.0)
	if rng.randf() < lucky:
		hit["lucky"] = true
