extends RefCounted
## Items: Loot, a sub-module of `items`. Monsters drop gold. When one dies, its gold is shared among the
## players who hurt it, by the damage each did (the same split combat-progression uses for XP), and goes
## straight into their bags.
##
##   gold = (base + per_level * monster level) * tier multiplier * a random spread of +-25%
##
## The numbers are placeholders: the browser game never recorded its drop tables, so they are
## settings (see the manifest) until you choose real ones. Items other than gold do not drop yet.
##
## Switched off, monsters drop nothing and everything else works as before.

const SPREAD := 0.25
const MAX_DROP := 1000000

var gold_base: float = 3.0
var gold_per_level: float = 2.0
var tier_multiplier: Dictionary = {"regular": 1.0, "elite": 2.0, "enhanced": 2.5, "boss": 8.0, "uber": 14.0, "world": 25.0}
var rng := RandomNumberGenerator.new()

var _items: Object
var _combat: Object
var _id: String = ""


func module_start(context: Dictionary) -> Variant:
	var services: Object = context["services"]
	_items = services.get_service("items.core")
	_combat = services.get_service("combat.core")
	if _items == null:
		return "the items module is not running"
	if _combat == null:
		return "the combat module is not running"
	_id = str(context["id"])
	var config: Dictionary = context.get("config", {})
	gold_base = clampf(float(config.get("gold_base", gold_base)), 0.0, 10000.0)
	gold_per_level = clampf(float(config.get("gold_per_level", gold_per_level)), 0.0, 10000.0)
	if config.get("tier_multiplier") is Dictionary:
		tier_multiplier = config["tier_multiplier"]
	rng.randomize()
	_combat.call("add_part", _id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _combat != null:
		_combat.call("remove_part", _id)
	_combat = null
	_items = null


## The gold one monster is worth, before it is shared. `roll` is a number from 0 to 1.
func gold_for(level: int, tier: String, roll: float) -> int:
	var multiplier: float = clampf(float(tier_multiplier.get(tier, 1.0)), 0.0, 1000.0)
	var spread: float = 1.0 + (clampf(roll, 0.0, 1.0) * 2.0 - 1.0) * SPREAD
	var gold: float = (gold_base + gold_per_level * float(maxi(level, 1))) * multiplier * spread
	return clampi(int(round(gold)), 0, MAX_DROP)


## Hook for combat: a monster died, so pay its gold to the players who hurt it.
func combat_monster_killed(mob: Dictionary) -> void:
	var hurt_by: Dictionary = mob.get("hurt_by", {})
	var total: float = 0.0
	for peer_id: int in hurt_by:
		total += maxf(float(hurt_by[peer_id]), 0.0)
	if total <= 0.0:
		return
	var kind: Dictionary = mob.get("kind", {})
	var gold := gold_for(int(kind.get("level", 1)), str(kind.get("tier", "regular")), rng.randf())
	if gold <= 0:
		return
	for peer_id: int in hurt_by:
		var share := int(round(float(gold) * maxf(float(hurt_by[peer_id]), 0.0) / total))
		if share > 0:
			_items.call("add_gold", peer_id, share)
