extends RefCounted
## Combat: Vitality, a sub-module of `combat`. Returns life to a player when their swing lands on a
## monster, using the original IRONCLAD hit effects:
##   life_on_hit   flat life per damaging swing, times the player's `heal`
##   Lucky Repair  each lucky hit (see combat-damage) restores 1.5% of maximum life times `heal`
##   lifesteal     share of the damage dealt returned as life (0 to MAX_LIFESTEAL)
##   life_on_kill  flat life when a monster dies after the player's last hit or effect, times `heal`
##   Heal Potion    `use_heal_potion(peer_id)` restores 35% of maximum life times `heal` (for an inventory)
## All of it is given through the parent's heal_player, so the healing scales of other parts (corrupted) apply.
## Life never goes above its maximum and a dead player is not healed. Plain life regeneration per
## second is the `life_regen` row the parent reads itself. Stores nothing.
##
## Switched off, a hit heals nobody.

const MAX_LIFESTEAL: float = 0.3
const LUCKY_REPAIR_SHARE: float = 0.015
const HEAL_POTION_SHARE: float = 0.35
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
func combat_player_hit(peer_id: int, fighter: Dictionary, outcome: Dictionary, dealt: float) -> void:
	if fighter["dead_ms"] != 0 or dealt <= 0.0:
		return
	var stats: Dictionary = fighter["stats"]
	var healing: float = maxf(float(stats.get("heal", 1.0)), 0.0)
	var heal: float = clampf(float(stats.get("life_on_hit", 0.0)), 0.0, MAX_LIFE_ON_HIT) * healing
	heal += dealt * clampf(float(stats.get("lifesteal", 0.0)), 0.0, MAX_LIFESTEAL)
	for hit: Dictionary in outcome["hits"]:
		if hit.get("lucky", false):
			heal += float(stats["life"]) * LUCKY_REPAIR_SHARE * healing
	_core.call("heal_player", peer_id, heal)


## Hook for the parent: the player who last hurt a monster that died is healed.
func combat_monster_killed(mob: Dictionary) -> void:
	var peer_id: int = int(mob.get("last_hit_by", -1))
	var fighter: Dictionary = _core.get("fighters").get(peer_id, {})
	if fighter.is_empty():
		return
	var stats: Dictionary = fighter["stats"]
	var gain: float = clampf(float(stats.get("life_on_kill", 0.0)), 0.0, MAX_LIFE_ON_HIT) * maxf(float(stats.get("heal", 1.0)), 0.0)
	_core.call("heal_player", peer_id, gain)


## A Heal Potion for a player: 35% of maximum life times healing. Returns the life restored.
func use_heal_potion(peer_id: int) -> float:
	var fighter: Dictionary = _core.get("fighters").get(peer_id, {})
	if fighter.is_empty():
		return 0.0
	var stats: Dictionary = fighter["stats"]
	return float(_core.call("heal_player", peer_id, float(stats["life"]) * HEAL_POTION_SHARE * maxf(float(stats.get("heal", 1.0)), 0.0)))
