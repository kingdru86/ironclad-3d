extends RefCounted
## Combat: Vitality, a sub-module of `combat`. Returns life to a player when their swing lands on
## a monster:
##   lifesteal         share of the damage dealt returned as life (0 to MAX_LIFESTEAL)
##   life_on_lucky_hit flat life for each lucky hit in the swing (needs combat-damage's lucky roll)
## Both are stat rows on the player's stat block; life never goes above its maximum, and a dead
## player is not healed. Plain life regeneration per second (`life_regen`) is a row the parent
## reads itself. Stores nothing.
##
## Switched off, a hit heals nobody.

const MAX_LIFESTEAL: float = 0.3
const MAX_LIFE_ON_LUCKY_HIT: float = 100000.0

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


## Hook for the parent: heals `fighter` for one swing that dealt `dealt` damage.
func combat_player_hit(_peer_id: int, fighter: Dictionary, outcome: Dictionary, dealt: float) -> void:
	if fighter["dead_ms"] != 0:
		return
	var stats: Dictionary = fighter["stats"]
	var heal: float = dealt * clampf(float(stats.get("lifesteal", 0.0)), 0.0, MAX_LIFESTEAL)
	var per_lucky: float = clampf(float(stats.get("life_on_lucky_hit", 0.0)), 0.0, MAX_LIFE_ON_LUCKY_HIT)
	if per_lucky > 0.0:
		for hit: Dictionary in outcome["hits"]:
			if hit.get("lucky", false):
				heal += per_lucky
	if heal > 0.0:
		fighter["hp"] = minf(float(stats["life"]), float(fighter["hp"]) + heal)
