extends RefCounted
## Combat: Attributes, a sub-module of `combat`. Strength, Intelligence, Willpower and Dexterity,
## with the numbers from the original IRONCLAD design (docs/design-reference/BALANCE.md and the
## original game's combat code):
##   Strength     +4 armor per point
##   Intelligence +4 resistance rating per point, against every damage type
##   Willpower    +0.2 energy regeneration, +1% healing and +2% overpower power per point
##   Dexterity    +0.2% critical chance and +0.15% dodge per point
## Every character starts with 10 of each. A class adds its profile's points once per ten levels
## (1 + floor((level - 1) / 10) stages), and gear or buffs add points through
## `fighter["bonus_attributes"]` (name -> points) before stats are built (at join and at every
## level-up). The class profile also sets life, armor, critical and damage percentages, and the
## primary attribute adds 1% damage per point. Stores nothing.
##
## Rows written to the stat block: armor, resist_rating (per damage type), crit, dodge, regen
## (energy per second), heal (1 = normal), overpower (chance), overpower_power (multiplier).
## Switched off, a player's stats are the class block alone.

const NAMES: Array = ["strength", "intelligence", "willpower", "dexterity"]
const BASE_POINTS: float = 10.0
const MAX_POINTS: float = 100000.0
const ARMOR_PER_STRENGTH: float = 4.0
const RATING_PER_INTELLIGENCE: float = 4.0
const REGEN_PER_WILLPOWER: float = 0.2
const HEAL_PER_WILLPOWER: float = 0.01
const OVERPOWER_PER_WILLPOWER: float = 0.02
const CRIT_PER_DEXTERITY: float = 0.002
const DODGE_PER_DEXTERITY: float = 0.0015
const DAMAGE_PER_PRIMARY: float = 0.01
const BASE_REGEN: float = 20.0
const BASE_OVERPOWER_CHANCE: float = 0.03
const MAX_CRIT: float = 0.75
const MAX_DODGE: float = 0.5
## The original's four-attribute class profiles for the six classes. From the browser game:
## Warrior = Juggernaut, Trojan = Ravager, Archer = Railgunner, Sorcerer = Pyrocore (fire and the
## elements), Cleric = Aegis (water healer). Paladin is this game's own holy fighter (Strength +
## Willpower). `points` are attribute points per stage; the
## percentages are the original's `hpPercent`, `armorPercent`, `critBonus`, `damageBonus`, `healBonus`.
const PROFILES: Dictionary = {
	"Warrior": {"primary": "strength", "points": {"strength": 8, "willpower": 4}, "hp": 0.04, "armor": 0.14, "crit": 0.0, "damage": 0.0, "heal": 0.0},
	"Trojan": {"primary": "strength", "points": {"strength": 8, "dexterity": 4}, "hp": -0.05, "armor": -0.08, "crit": 0.015, "damage": 0.08, "heal": 0.0},
	"Archer": {"primary": "dexterity", "points": {"dexterity": 8, "strength": 4}, "hp": 0.0, "armor": 0.0, "crit": 0.02, "damage": 0.04, "heal": 0.0},
	"Sorcerer": {"primary": "intelligence", "points": {"intelligence": 8, "willpower": 4}, "hp": 0.0, "armor": 0.0, "crit": 0.0, "damage": 0.06, "heal": 0.0},
	"Paladin": {"primary": "strength", "points": {"strength": 7, "willpower": 5}, "hp": 0.05, "armor": 0.06, "crit": 0.0, "damage": 0.03, "heal": 0.06},
	"Cleric": {"primary": "willpower", "points": {"willpower": 8, "intelligence": 4}, "hp": 0.05, "armor": 0.02, "crit": 0.0, "damage": 0.0, "heal": 0.18},
}
## Classes not listed (and the parent's "Fighter") use this profile.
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


## The profile of `class_id`, or the default one.
static func profile_of(class_id: String) -> Dictionary:
	return PROFILES[class_id if PROFILES.has(class_id) else DEFAULT_CLASS]


## The four attributes of a `class_id` fighter at `level`, with `bonus` points (name -> number)
## added. Unknown names and non-numbers in `bonus` are ignored; every result is 0 to MAX_POINTS.
static func attributes_of(class_id: String, level: int, bonus: Variant = {}) -> Dictionary:
	var points: Dictionary = profile_of(class_id)["points"]
	var stages: int = 1 + (maxi(level, 1) - 1) / 10
	var result: Dictionary = {}
	for name: String in NAMES:
		var value: float = BASE_POINTS + float(points.get(name, 0)) * float(stages)
		if bonus is Dictionary:
			var extra: Variant = bonus.get(name)
			if typeof(extra) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(extra)):
				value += float(extra)
		result[name] = clampf(value, 0.0, MAX_POINTS)
	return result


## Hook for the parent: stores the attributes on the fighter and writes their stat rows.
func combat_stats(stats: Dictionary, fighter: Dictionary) -> void:
	var class_id: String = str(fighter.get("class", ""))
	var profile: Dictionary = profile_of(class_id)
	var attributes: Dictionary = attributes_of(class_id, int(fighter.get("level", 1)), fighter.get("bonus_attributes", {}))
	fighter["attributes"] = attributes
	stats["life"] = int(round(float(stats["life"]) * (1.0 + float(profile["hp"]))))
	stats["armor"] = (float(stats.get("armor", 0.0)) + attributes["strength"] * ARMOR_PER_STRENGTH) * (1.0 + float(profile["armor"]))
	stats["damage"] = _scaled_damage(stats["damage"], (1.0 + attributes[profile["primary"]] * DAMAGE_PER_PRIMARY) * (1.0 + float(profile["damage"])))
	stats["crit"] = minf(float(stats.get("crit", 0.0)) + attributes["dexterity"] * CRIT_PER_DEXTERITY + float(profile["crit"]), MAX_CRIT)
	stats["dodge"] = minf(float(stats.get("dodge", 0.0)) + attributes["dexterity"] * DODGE_PER_DEXTERITY, MAX_DODGE)
	stats["regen"] = float(stats.get("regen", BASE_REGEN)) + attributes["willpower"] * REGEN_PER_WILLPOWER
	stats["heal"] = float(stats.get("heal", 1.0)) + attributes["willpower"] * HEAL_PER_WILLPOWER + float(profile["heal"])
	stats["overpower"] = float(stats.get("overpower", BASE_OVERPOWER_CHANCE))
	stats["overpower_power"] = float(stats.get("overpower_power", 1.0)) + attributes["willpower"] * OVERPOWER_PER_WILLPOWER
	var ratings: Dictionary = stats.get("resist_rating", {})
	for damage_type: String in Rules.DAMAGE_TYPES:
		ratings[damage_type] = float(ratings.get(damage_type, 0.0)) + attributes["intelligence"] * RATING_PER_INTELLIGENCE
	stats["resist_rating"] = ratings


## `damage` ([low, high]) with both ends multiplied by `factor`.
static func _scaled_damage(damage: Array, factor: float) -> Array:
	return [float(damage[0]) * factor, float(damage[1]) * factor]
