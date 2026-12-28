extends RefCounted
## Combat: Danger, a sub-module of `combat`. The farther from Foundry City a monster lives, the
## stronger it is. Each time a monster (re)spawns, the distance from the town centre to its home
## gives it extra levels: none within `calm_m`, then one more every `metres_per_level`, up to
## `max_level` in all. Every extra level adds `life_per_level` to its life, `damage_per_level` to
## its damage and `defence_per_level` to its armor and resistance (shares of its own values).
## A higher level also means more XP and gold, since progression and loot read the level.
##
## Monsters in and around town (the guards) gain nothing. It stores nothing; switched off, every
## monster is as its kind says.

const Rules := preload("res://modules/combat/rules.gd")

var calm_m := 60.0
var metres_per_level := 25.0
var max_level := 120
var life_per_level := 0.12
var damage_per_level := 0.08
var defence_per_level := 0.06
var _core: Object
var _id := ""


func module_start(context: Dictionary) -> Variant:
	_core = context["services"].get_service("combat.core")
	if _core == null:
		return "the combat module is not running"
	var config: Dictionary = context["config"]
	calm_m = clampf(Rules._number(config.get("calm_m"), calm_m), 0.0, 10000.0)
	metres_per_level = clampf(Rules._number(config.get("metres_per_level"), metres_per_level), 1.0, 10000.0)
	max_level = clampi(int(Rules._number(config.get("max_level"), max_level)), 1, 1000)
	life_per_level = clampf(Rules._number(config.get("life_per_level"), life_per_level), 0.0, 10.0)
	damage_per_level = clampf(Rules._number(config.get("damage_per_level"), damage_per_level), 0.0, 10.0)
	defence_per_level = clampf(Rules._number(config.get("defence_per_level"), defence_per_level), 0.0, 10.0)
	_id = str(context["id"])
	_core.call("add_part", _id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _core != null:
		_core.call("remove_part", _id)
	_core = null


## Extra levels for a monster whose home is `metres` from the town centre.
func extra_levels(metres: float) -> int:
	return maxi(int(floor((metres - calm_m) / metres_per_level)) + 1, 0) if metres > calm_m else 0


## Hook for the parent: `mob` was just (re)spawned with its own copy of its kind.
func combat_mob_spawned(mob: Dictionary) -> void:
	var kind: Dictionary = mob["kind"]
	if kind.get("danger_scaled", false):
		return
	kind["danger_scaled"] = true
	var center: Vector2 = _core.get("safe_center")
	var home: Vector3 = mob["home"]
	var base_level := int(kind.get("level", 1))
	var extra := mini(extra_levels(Vector2(home.x - center.x, home.z - center.y).length()), max_level - base_level)
	if extra <= 0:
		return
	kind["level"] = base_level + extra
	var life_scale := 1.0 + life_per_level * extra
	var damage_scale := 1.0 + damage_per_level * extra
	var defence_scale := 1.0 + defence_per_level * extra
	kind["life"] = maxi(int(round(float(kind["life"]) * life_scale)), 1)
	kind["damage"] = [float(kind["damage"][0]) * damage_scale, float(kind["damage"][1]) * damage_scale]
	if kind.get("base_damage") is Array:
		kind["base_damage"] = kind["damage"].duplicate()
	for key: String in ["armor", "resistance"]:
		kind[key] = float(kind.get(key, 0.0)) * defence_scale
	for key: String in ["shield", "shield_max"]:
		if kind.has(key):
			kind[key] = float(kind[key]) * life_scale
	mob["hp"] = float(kind["life"])
