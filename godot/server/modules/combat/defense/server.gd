extends RefCounted
## Combat: Realm Defense, a sub-module of `combat`. A defender's `resist` dictionary (realm name
## -> 0 to 1) reduces damage of that realm (fire, cold, lightning, poison, shadow), capped at
## MAX_RESIST so nobody becomes immune. It is a separate multiplier from armor and `resistance`,
## which the parent already applies. Stores nothing.
##
## Switched off, realm hits are reduced by `resistance` only, and `resist` is ignored.

const MAX_RESIST: float = 0.7
const Rules := preload("res://modules/combat/rules.gd")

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


## Hook for the parent: cuts a realm hit by the defender's resist to that realm.
func combat_modify_hit(_attacker: Dictionary, defender: Dictionary, hit: Dictionary, _rng: RandomNumberGenerator) -> void:
	var realm: String = str(hit.get("type", ""))
	if not Rules.REALMS.has(realm):
		return
	var resist: Variant = defender.get("resist", {})
	if resist is Dictionary:
		hit["amount"] = float(hit["amount"]) * (1.0 - clampf(float(resist.get(realm, 0.0)), 0.0, MAX_RESIST))
