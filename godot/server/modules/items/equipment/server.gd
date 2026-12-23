extends RefCounted
## Items: Equipment, a sub-module of `items` that also plugs into `combat`. Rolled gear from the bag
## can be worn in its slot (Head, Chest, Shoulders, Arms, Hands, Legs, Boots, Off-hand, Amulet,
## Weapon, Cape), one piece per slot, and what is worn adds to the player's combat stats.
##
## Hands (see gear.gd WEAPONS, CLASS_ONLY and CLASS_GEAR): any class may wield any kind except the
## class-only ones (bows, crossbows and quivers are the Archer's). A two-handed weapon empties the off-hand (into the bag), except that a bow or
## crossbow keeps a quiver. A class that dual wields may hold a second one-handed weapon in the
## off-hand, where it counts at half its base damage.
##
##   client: {"op":"equip","slot":3}               wears bag slot 3 (what was worn there swaps into
##                                                 that bag slot, so a swap never needs a free slot)
##           {"op":"equip","slot":3,"hand":"off"}  a one-handed weapon into the off-hand (dual wield)
##           {"op":"unequip","worn":"head"}        takes it off into the bag
##   server: {"op":"worn","slots":{"head": <gear view>, ...},"bp":total}  after joining and every change
##   refusals: "slot", "not_gear", "class" (not for your class, or bound to another), "hands" (no
##   off-hand with a two-handed weapon, or a two-handed weapon in the off-hand), "empty", "full"
##
## Worn gear is kept on the saved bag (part record "items-equipment"), so a swap between bag and
## body is one save and can never duplicate or lose an item.
##
## Stats: weapon base damage adds to damage (half for an off-hand weapon), other base values to
## armour, bows and crossbows set the attack range, and each affix to its
## combat stat (percent affixes as fractions). Attack Speed, Cooldown Reduction and Movement Speed
## have no combat stat yet, so they show on the item but do nothing for now.
##
## Switched off: nothing can be equipped and worn gear adds nothing; what was worn stays saved and
## counts again when the part is back.

const Gear := preload("res://modules/items/gear.gd")
const PART := "items-equipment"
## Affix -> [combat stat, divisor]. Percent affixes are divided by 100.
const STAT := {
	"life": ["life", 1.0], "reduction": ["damage_reduction", 100.0], "critical": ["crit_damage", 100.0],
	"plating": ["armor", 1.0], "force": ["damage", 1.0], "precision": ["crit", 100.0],
	"evasion": ["dodge", 100.0], "block": ["block_chance", 100.0], "capacity": ["energy", 1.0],
	"efficiency": ["cost_reduction", 100.0], "generation": ["resource_generation", 100.0],
	"recovery": ["life_on_hit", 1.0], "scavenging": ["life_on_kill", 1.0], "retaliation": ["thorns", 1.0],
	"fortune": ["lucky_hit_bonus", 100.0], "exposure": ["vulnerable_multiplier", 100.0], "repairBoost": ["heal", 100.0],
}
## Affixes that add to a resistance rating instead.
const RESIST := {"fire": "fire", "lightning": "lightning", "physicalWard": "physical"}
## Starting values for stats a player may not have yet, so a bonus adds to the real default.
const DEFAULTS := {"crit_damage": 1.5, "vulnerable_multiplier": 1.2, "heal": 1.0, "energy": 100.0}
## How much of an off-hand weapon's base damage counts.
const OFF_HAND_SHARE := 0.5
const QUIVER_WEAPONS := ["bow", "crossbow"]
## Bare hands: a punch reaches this far (metres) and hits for this share of the class's damage,
## whatever the class. A weapon gives back the class's reach (or its own, for ranged weapons).
const UNARMED_RANGE := 1.2
const UNARMED_POWER := 0.4

var _items: Object
var _events
var _combat: Object
var _id: String = ""
## Character key -> {slot: gear}, for players whose bags are open (combat looks fighters up by key).
var _worn_by_key: Dictionary = {}


func module_start(context: Dictionary) -> Variant:
	var services: Object = context["services"]
	_items = services.get_service("items.core")
	if _items == null:
		return "the items module is not running"
	_combat = services.get_service("combat.core")
	_events = context.get("events")
	_id = str(context["id"])
	_items.call("add_part", _id, self)
	if _combat != null:
		_combat.call("add_part", _id, self)
	for peer_id: int in _items.call("peers"):
		items_joined(peer_id)
	return true


func module_stop(_context: Dictionary) -> void:
	var peers: Array = _items.call("peers") if _items != null else []
	_worn_by_key.clear()
	if _items != null:
		_items.call("remove_part", _id)
	if _combat != null:
		_combat.call("remove_part", _id)
		for peer_id: int in peers:
			_restat(peer_id)
	_items = null
	_combat = null


## What a player wears: slot -> gear (cleaned; broken pieces are left out).
func worn_of(peer_id: int) -> Dictionary:
	var record: Dictionary = _items.call("part_data", peer_id, PART)
	if record.is_empty() or not record.get("worn") is Dictionary:
		return {}
	var worn := {}
	for slot: Variant in record["worn"]:
		var gear := Gear.clean(record["worn"][slot])
		if not gear.is_empty() and (gear["slot"] == slot or (slot == "offhand" and gear["slot"] == "weapon")):
			worn[slot] = gear
	return worn


## Wears the gear in bag slot `index` (`hand` "off" puts a one-handed weapon in the off-hand).
## Returns "" when it worked, otherwise the reason.
func equip(peer_id: int, index: Variant, hand: String = "main") -> String:
	var bag: Dictionary = _items.call("bag_of", peer_id)
	if bag.is_empty() or not (index is int or index is float) or int(index) < 0 or int(index) >= bag["slots"].size():
		return "slot"
	var item: Dictionary = bag["slots"][int(index)]
	var gear := Gear.clean(item.get("gear"))
	if item.get("id") != Gear.ID or gear.is_empty():
		return "not_gear"
	var class_id := _class_of(peer_id)
	var needed := str(gear.get("class", ""))
	if not needed.is_empty() and needed.to_lower() != class_id.to_lower():
		return "class"
	var worn := worn_of(peer_id)
	var target: String = gear["slot"]
	var kind := str(gear.get("kind", ""))
	var main: Dictionary = worn.get("weapon", {})
	var clear_off := false
	if target == "weapon" and hand == "off":
		if Gear.hands_of(gear) == 2 or (not main.is_empty() and Gear.hands_of(main) == 2):
			return "hands"
		if not Gear.class_allows(class_id, "dual", kind):
			return "class"
		target = "offhand"
	elif target == "weapon":
		if not Gear.class_allows(class_id, "main", kind):
			return "class"
		var off: Dictionary = worn.get("offhand", {})
		clear_off = Gear.hands_of(gear) == 2 and not off.is_empty() \
			and not (off.get("slot") == "offhand" and off.get("kind") == "quiver" and QUIVER_WEAPONS.has(kind))
	elif target == "offhand":
		if not Gear.class_allows(class_id, "off", kind):
			return "class"
		if not main.is_empty() and Gear.hands_of(main) == 2 and not (kind == "quiver" and QUIVER_WEAPONS.has(str(main.get("kind", "")))):
			return "hands"
	# Taking the new piece out of the bag frees its slot unless an old piece swaps into it.
	if clear_off and int(_items.call("free_slots", peer_id)) + (0 if worn.has(target) else 1) < 1:
		return "full"
	if worn.has(target):
		# The piece taken off goes into the bag slot the new one leaves, so the order stays put.
		bag["slots"][int(index)] = {"uid": bag["uid"], "id": Gear.ID, "qty": 1, "gear": worn[target]}
		bag["uid"] = int(bag["uid"]) + 1
	else:
		bag["slots"].remove_at(int(index))
	if clear_off:
		bag["slots"].append({"uid": bag["uid"], "id": Gear.ID, "qty": 1, "gear": worn["offhand"]})
		bag["uid"] = int(bag["uid"]) + 1
		worn.erase("offhand")
	worn[target] = gear
	_store(peer_id, worn)
	return ""


## Takes off what is worn in `slot`. Returns "" when it worked, otherwise the reason.
func unequip(peer_id: int, slot: Variant) -> String:
	var worn := worn_of(peer_id)
	if not slot is String or not worn.has(slot):
		return "empty"
	if int(_items.call("free_slots", peer_id)) <= 0:
		return "full"
	var bag: Dictionary = _items.call("bag_of", peer_id)
	bag["slots"].append({"uid": bag["uid"], "id": Gear.ID, "qty": 1, "gear": worn[slot]})
	bag["uid"] = int(bag["uid"]) + 1
	worn.erase(slot)
	_store(peer_id, worn)
	return ""


## Takes everything a player wears off them and returns it (for a death bag); [] if nothing.
func strip(peer_id: int) -> Array:
	var worn := worn_of(peer_id)
	if worn.is_empty():
		return []
	var removed: Array = worn.values()
	_store(peer_id, {})
	return removed


func _store(peer_id: int, worn: Dictionary) -> void:
	var record: Dictionary = _items.call("part_data", peer_id, PART)
	record["worn"] = worn
	_worn_by_key[str(_items.call("key_of", peer_id))] = worn
	_items.call("commit", peer_id)
	_send(peer_id)
	_restat(peer_id)
	if _events != null:
		# For modules that show what is worn (appearance).
		_events.publish("items.worn_changed", {"peer": peer_id})


# --- hooks for items ------------------------------------------------------------

func items_op(peer_id: int, message: Dictionary) -> bool:
	var reason := ""
	match str(message.get("op", "")):
		"equip":
			reason = equip(peer_id, message.get("slot"), "off" if message.get("hand") == "off" else "main")
		"unequip":
			reason = unequip(peer_id, message.get("worn"))
		_:
			return false
	if not reason.is_empty():
		_items.call("deny", peer_id, reason)
	return true


func items_joined(peer_id: int) -> void:
	_worn_by_key[str(_items.call("key_of", peer_id))] = worn_of(peer_id)
	_send(peer_id)
	_restat(peer_id)


func items_leaving(peer_id: int) -> void:
	_worn_by_key.erase(str(_items.call("key_of", peer_id)))


## The client's view of what is worn, and the total Battle Power.
func view_of(peer_id: int) -> Dictionary:
	var slots := {}
	var bp := 0
	var worn := worn_of(peer_id)
	for slot: String in worn:
		slots[slot] = Gear.describe(worn[slot])
		bp += Gear.battle_power(worn[slot])
	return {"op": "worn", "slots": slots, "bp": bp}


func _send(peer_id: int) -> void:
	var view := view_of(peer_id)
	_items.call("send_to", peer_id, view)
	if _events != null:
		# What the character wears, for modules that show it (identity): {key, worn: [{slot, name, rarity, color, kind}]}.
		var shown: Array = []
		for slot: String in view["slots"]:
			var gear: Dictionary = view["slots"][slot]
			shown.append({"slot": slot, "name": gear["name"], "rarity": gear["rarity"], "color": gear["color"], "kind": gear["kind"]})
		_events.publish("items.worn", {"key": str(_items.call("key_of", peer_id)), "worn": shown})


# --- hooks for combat -----------------------------------------------------------

## Adds every worn piece's base value and affixes to the player's combat stats.
func combat_stats(stats: Dictionary, fighter: Dictionary) -> void:
	var worn: Dictionary = _worn_by_key.get(str(fighter.get("key", "")), {})
	if not worn.has("weapon"):
		_bare_hands(stats)
	for slot: String in worn:
		var gear: Dictionary = worn[slot]
		if gear["base_type"] == "damage":
			_add_damage(stats, float(gear["base"]) * (OFF_HAND_SHARE if slot == "offhand" else 1.0))
			if slot == "weapon" and float(Gear.WEAPONS.get(str(gear.get("kind", "")), {}).get("range", 0.0)) > 0.0:
				stats["range"] = float(Gear.WEAPONS[gear["kind"]]["range"])
		else:
			stats["armor"] = float(stats.get("armor", 0.0)) + float(gear["base"])
		for affix: Dictionary in gear["affixes"]:
			add_affix(stats, str(affix["type"]), float(affix["value"]))


## Fists: short reach and a fraction of the class's damage (before gear and affixes add theirs).
static func _bare_hands(stats: Dictionary) -> void:
	stats["range"] = minf(float(stats.get("range", UNARMED_RANGE)), UNARMED_RANGE)
	var damage: Variant = stats.get("damage", [0, 0])
	if damage is Array and damage.size() == 2:
		stats["damage"] = [maxf(1.0, float(damage[0]) * UNARMED_POWER), maxf(1.0, float(damage[1]) * UNARMED_POWER)]


## Adds one affix to a stat block.
static func add_affix(stats: Dictionary, type: String, value: float) -> void:
	if RESIST.has(type):
		var ratings: Dictionary = stats.get("resist_rating", {})
		ratings[RESIST[type]] = float(ratings.get(RESIST[type], 0.0)) + value
		stats["resist_rating"] = ratings
		return
	if not STAT.has(type):
		return
	var key: String = STAT[type][0]
	var amount: float = value / float(STAT[type][1])
	if key == "damage":
		_add_damage(stats, amount)
	elif key == "life":
		stats["life"] = int(round(float(stats.get("life", 0)) + amount))
	else:
		stats[key] = float(stats.get(key, DEFAULTS.get(key, 0.0))) + amount


static func _add_damage(stats: Dictionary, amount: float) -> void:
	var damage: Variant = stats.get("damage", [0, 0])
	if damage is Array and damage.size() == 2:
		stats["damage"] = [float(damage[0]) + amount, float(damage[1]) + amount]


## Rebuilds a fighter's stats after the worn gear changed, keeping life within the new maximum.
func _restat(peer_id: int) -> void:
	if _combat == null:
		return
	var fighters: Variant = _combat.get("fighters")
	if not fighters is Dictionary or not fighters.has(peer_id):
		return
	var fighter: Dictionary = fighters[peer_id]
	fighter["stats"] = _combat.call("build_stats", fighter)
	fighter["hp"] = minf(float(fighter.get("hp", 0.0)), float(fighter["stats"]["life"]))
	_combat.call("send", peer_id, _combat.call("sheet_for", fighter))


func _class_of(peer_id: int) -> String:
	var fighters: Variant = _combat.get("fighters") if _combat != null else null
	if fighters is Dictionary and fighters.has(peer_id):
		return str(fighters[peer_id].get("class", ""))
	return ""
