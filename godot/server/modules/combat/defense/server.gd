extends RefCounted
## Combat: Defense, a sub-module of `combat`. The original IRONCLAD layered defense
## (docs/design-reference/BALANCE.md), replacing the parent's single armor/resistance formula:
##   armor reduction   min(85%, armor / (armor + 600 + level x 10)), against every damage type
##   resistance        min(70%, rating / (rating + 500 + level x 5)) for the hit's damage type
##   other reduction   `damage_reduction` (0 to 0.75)
##   blocked share     1 - (1 - armor) x (1 - resistance) x (1 - other)
## `level` is the defender's own. A resistance rating is `resist_rating[type]` (Intelligence and gear
## write it) plus the class block's flat `resistance`, which counts for every type except physical.
## Block: `block_chance` (0 to 0.5) is rolled on every landed hit; a block cuts it by 35%.
## Also reports toughness: life divided by the damage that gets through to the least protected type.
## Stores nothing.
##
## Switched off, the parent's simple formula applies (armor for physical, resistance for the rest)
## and nothing blocks.

const MAX_ARMOR_REDUCTION: float = 0.85
const MAX_RESIST: float = 0.7
const MAX_OTHER_REDUCTION: float = 0.75
const MAX_BLOCK_CHANCE: float = 0.5
const BLOCK_REDUCTION: float = 0.35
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


## The resistance rating of `defender` against `damage_type`.
static func rating_of(defender: Dictionary, damage_type: String) -> float:
	var rating: float = 0.0
	var ratings: Variant = defender.get("resist_rating", {})
	if ratings is Dictionary:
		rating += maxf(float(ratings.get(damage_type, 0.0)), 0.0)
	if damage_type != "physical":
		rating += maxf(float(defender.get("resistance", 0.0)), 0.0)
	return rating


## The share of `damage_type` damage `defender` blocks, 0 to 1.
static func blocked_share(defender: Dictionary, damage_type: String) -> float:
	var level: int = maxi(int(defender.get("level", 1)), 1)
	var armor: float = maxf(float(defender.get("armor", 0.0)), 0.0)
	var armor_reduction: float = minf(MAX_ARMOR_REDUCTION, armor / (armor + 600.0 + level * 10.0)) if armor > 0.0 else 0.0
	var rating: float = rating_of(defender, damage_type)
	var resist: float = minf(MAX_RESIST, rating / (rating + 500.0 + level * 5.0)) if rating > 0.0 else 0.0
	var other: float = clampf(float(defender.get("damage_reduction", 0.0)), 0.0, MAX_OTHER_REDUCTION)
	return 1.0 - (1.0 - armor_reduction) * (1.0 - resist) * (1.0 - other)


## Life divided by the share of damage that gets through, for the least protected damage type.
static func toughness(defender: Dictionary) -> int:
	var worst: float = 1.0
	for damage_type: String in Rules.DAMAGE_TYPES:
		worst = minf(worst, 1.0 - blocked_share(defender, damage_type))
	return int(round(float(defender.get("life", 0)) / maxf(worst, 0.05)))


## Hook for the parent: replaces the armor/resistance formula.
func combat_mitigation(defender: Dictionary, damage_type: String, _attacker_level: int) -> float:
	return blocked_share(defender, damage_type)


## Hook for the parent: one block roll per landed hit.
func combat_modify_hit(_attacker: Dictionary, defender: Dictionary, hit: Dictionary, rng: RandomNumberGenerator) -> void:
	var chance: float = clampf(float(defender.get("block_chance", 0.0)), 0.0, MAX_BLOCK_CHANCE)
	if chance > 0.0 and rng.randf() < chance:
		hit["amount"] = float(hit["amount"]) * (1.0 - BLOCK_REDUCTION)
		hit["blocked"] = true
