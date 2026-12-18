extends RefCounted
## Combat: Attributes, a sub-module of `combat`. Gives every player Strength, Intelligence,
## Willpower and Dexterity and turns them into stat rows, the way Diablo 4 does:
##   Strength     -> armor
##   Intelligence -> resistance, and a resist against every realm
##   Willpower    -> overpower chance
##   Dexterity    -> critical chance and dodge
## An attribute is one number: the class's base, plus its gain for each level above 1, plus
## `fighter["bonus_attributes"]` (name -> points) when a gear or buff module sets it before stats
## are built (at join and at every level-up). Stores nothing.
##
## Switched off, a player's stats are the class block alone; nothing else changes.

const NAMES: Array = ["strength", "intelligence", "willpower", "dexterity"]
const MAX_POINTS: float = 100000.0
const ARMOR_PER_STRENGTH: float = 1.0
const RESISTANCE_PER_INTELLIGENCE: float = 0.5
const REALM_RESIST_PER_INTELLIGENCE: float = 0.0005
const OVERPOWER_PER_WILLPOWER: float = 0.0004
const CRIT_PER_DEXTERITY: float = 0.0004
const DODGE_PER_DEXTERITY: float = 0.0002
const MAX_CRIT: float = 0.75
const MAX_DODGE: float = 0.5
const MAX_OVERPOWER: float = 0.5
const MAX_REALM_RESIST: float = 0.7
## [strength, intelligence, willpower, dexterity] at level 1, and gained per level above 1.
const BASE: Dictionary = {
	"Warrior": [24, 6, 10, 10], "Trojan": [20, 6, 10, 16], "Archer": [10, 8, 10, 24],
	"Mage": [6, 26, 14, 8], "Paladin": [20, 12, 18, 8], "Assassin": [10, 8, 8, 26],
}
const GAIN: Dictionary = {
	"Warrior": [2.0, 0.5, 1.0, 0.5], "Trojan": [1.5, 0.5, 1.0, 1.0], "Archer": [0.5, 0.5, 0.5, 2.0],
	"Mage": [0.5, 2.0, 1.0, 0.5], "Paladin": [1.5, 0.5, 1.5, 0.5], "Assassin": [0.5, 0.5, 0.5, 2.0],
}
## Classes not listed (and the parent's "Fighter") use this row.
const DEFAULT_CLASS: String = "Warrior"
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


## The four attributes of a `class_id` fighter at `level`, with `bonus` points (name -> number)
## added. Unknown names and non-numbers in `bonus` are ignored; every result is 0 to MAX_POINTS.
static func attributes_of(class_id: String, level: int, bonus: Variant = {}) -> Dictionary:
	var key: String = class_id if BASE.has(class_id) else DEFAULT_CLASS
	var result: Dictionary = {}
	for index in NAMES.size():
		var points: float = float(BASE[key][index]) + float(GAIN[key][index]) * float(maxi(level, 1) - 1)
		if bonus is Dictionary:
			var extra: Variant = bonus.get(NAMES[index])
			if typeof(extra) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(extra)):
				points += float(extra)
		result[NAMES[index]] = clampf(points, 0.0, MAX_POINTS)
	return result


## Hook for the parent: stores the attributes on the fighter and adds their stat rows.
func combat_stats(stats: Dictionary, fighter: Dictionary) -> void:
	var attributes: Dictionary = attributes_of(str(fighter.get("class", "")), int(fighter.get("level", 1)),
		fighter.get("bonus_attributes", {}))
	fighter["attributes"] = attributes
	stats["armor"] = float(stats.get("armor", 0.0)) + attributes["strength"] * ARMOR_PER_STRENGTH
	stats["resistance"] = float(stats.get("resistance", 0.0)) + attributes["intelligence"] * RESISTANCE_PER_INTELLIGENCE
	stats["overpower"] = minf(float(stats.get("overpower", 0.0)) + attributes["willpower"] * OVERPOWER_PER_WILLPOWER, MAX_OVERPOWER)
	stats["crit"] = minf(float(stats.get("crit", 0.0)) + attributes["dexterity"] * CRIT_PER_DEXTERITY, MAX_CRIT)
	stats["dodge"] = minf(float(stats.get("dodge", 0.0)) + attributes["dexterity"] * DODGE_PER_DEXTERITY, MAX_DODGE)
	var resist: Dictionary = stats.get("resist", {})
	for realm: String in Rules.REALMS:
		resist[realm] = minf(float(resist.get(realm, 0.0)) + attributes["intelligence"] * REALM_RESIST_PER_INTELLIGENCE, MAX_REALM_RESIST)
	stats["resist"] = resist
