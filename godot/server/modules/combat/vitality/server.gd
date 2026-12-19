extends RefCounted
## Combat: Vitality, a sub-module of `combat`. Returns life to a player when their swing lands on a
## monster, using the original IRONCLAD hit effects:
##   life_on_hit   flat life per damaging swing, times the player's `heal`
##   Lucky Repair  each lucky hit (see combat-damage) restores 1.5% of maximum life times `heal`
##   lifesteal     share of the damage dealt returned as life (0 to MAX_LIFESTEAL)
## While corrupted (the status row) the life on hit and Lucky Repair, and lifesteal, return 35% less.
## Life never goes above its maximum and a dead player is not healed. Plain life regeneration per
## second is the `life_regen` row the parent reads itself. Stores nothing.
##
## Switched off, a hit heals nobody.

const MAX_LIFESTEAL: float = 0.3
const LUCKY_REPAIR_SHARE: float = 0.015
## Healing received while corrupted (a status row from combat-statuses).
const CORRUPTED_HEALING: float = 0.65
const MAX_LIFE_ON_HIT: float = 100000.0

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
	if fighter["dead_ms"] != 0 or dealt <= 0.0:
		return
	var stats: Dictionary = fighter["stats"]
	var healing: float = maxf(float(stats.get("heal", 1.0)), 0.0)
	var corruption: float = CORRUPTED_HEALING if float(stats.get("corrupted", 0.0)) > 0.0 else 1.0
	healing *= corruption
	var heal: float = clampf(float(stats.get("life_on_hit", 0.0)), 0.0, MAX_LIFE_ON_HIT) * healing
	heal += dealt * clampf(float(stats.get("lifesteal", 0.0)), 0.0, MAX_LIFESTEAL) * corruption
	for hit: Dictionary in outcome["hits"]:
		if hit.get("lucky", false):
			heal += float(stats["life"]) * LUCKY_REPAIR_SHARE * healing
	if heal > 0.0:
		fighter["hp"] = minf(float(stats["life"]), float(fighter["hp"]) + heal)
