extends RefCounted
## Combat: Thorns, a sub-module of `combat`. A player whose stat block has `thorns` hurts the monster
## that hits them: each landed hit reflects `thorns` damage (0 to MAX_THORNS), reduced by the monster's
## physical protection as the original did. Reflected damage goes through any shield the monster has,
## is credited to the player like their own hits (so XP is shared by it), and can kill. A hit that
## kills the player reflects nothing. Stores nothing.
##
## Switched off, being hit hurts nobody back.

const Rules := preload("res://modules/combat/rules.gd")
const MAX_THORNS: float = 100000.0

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


## Hook for the parent: a monster hit `peer_id`, so reflect damage back.
func combat_monster_hit(mob: Dictionary, peer_id: int, outcome: Dictionary, now_ms: int) -> void:
	var fighter: Dictionary = _core.get("fighters").get(peer_id, {})
	if fighter.is_empty() or float(fighter["hp"]) <= 0.0 or mob["dead_ms"] != 0:
		return
	var landed: int = 0
	for hit: Dictionary in outcome["hits"]:
		if not hit["dodged"]:
			landed += 1
	var thorns: float = clampf(float(fighter["stats"].get("thorns", 0.0)), 0.0, MAX_THORNS)
	if landed == 0 or thorns <= 0.0:
		return
	var kind: Dictionary = mob["kind"]
	var level: int = int(fighter["level"])
	var blocked: float = _blocked(kind, level)
	var reflected: float = _core.call("absorb_mob", mob, thorns * landed * (1.0 - blocked))
	mob["hp"] = maxf(float(mob["hp"]) - reflected, 0.0)
	mob["last_hit_by"] = peer_id
	mob["hurt_by"][peer_id] = float(mob["hurt_by"].get(peer_id, 0.0)) + reflected
	_core.call("kill_mob", mob, now_ms)


## The share of physical damage the monster blocks, by the defense part when there is one.
func _blocked(kind: Dictionary, level: int) -> float:
	var mitigator: Variant = _core.call("mitigator")
	if mitigator != null:
		return clampf(float(mitigator.call("combat_mitigation", kind, "physical", level)), 0.0, 0.95)
	return Rules.mitigation(kind, "physical", level)
