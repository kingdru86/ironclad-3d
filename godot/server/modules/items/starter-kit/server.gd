extends RefCounted
## Items: Starter Kit, a part of `items`. The first time a character enters the world it is given
## a common level 1 weapon for its class (setting `weapons`) and common level 1 armour for the
## slots in `armour` (a chest piece and boots by default), worn at once when items-equipment is
## running and otherwise left in the bag. Each character gets the kit once: the bag remembers it
## (part record "items-starter-kit"), so a kit sold or lost is not handed out again.
##
## Switched off, new characters start with nothing, as before.

const Gear := preload("res://modules/items/gear.gd")
const PART := "items-starter-kit"
const EQUIPMENT := "items-equipment"

var _items: Object
var _world: Object
var _id := ""
var weapons: Dictionary = {}
var armour: Array = []


func module_start(context: Dictionary) -> Variant:
	var services: Object = context["services"]
	_items = services.get_service("items.core")
	_world = services.get_service("world.players")
	if _items == null or _world == null:
		return "the items module and world.players are required"
	var config: Dictionary = context.get("config", {})
	weapons = config.get("weapons", {}) if config.get("weapons") is Dictionary else {}
	armour = (config.get("armour", []) as Array).filter(func(slot): return Gear.SLOTS.has(slot)) if config.get("armour") is Array else []
	_id = str(context["id"])
	_items.call("add_part", _id, self)
	for peer_id: int in _items.call("peers"):
		items_joined(peer_id)
	return true


func module_stop(_context: Dictionary) -> void:
	if _items != null:
		_items.call("remove_part", _id)
	_items = null


## Hook for the parent: a character entering the world for the first time gets its kit.
func items_joined(peer_id: int) -> void:
	var record: Dictionary = _items.call("part_data", peer_id, PART)
	if record.get("given", false):
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var kit: Array = []
	var kind := str(weapons.get(_world.call("class_of", peer_id), ""))
	if Gear.WEAPONS.has(kind):
		kit.append(Gear.make("weapon", 0, 0, 1, rng, [], kind))
	for slot: String in armour:
		kit.append(Gear.make(slot, 0, 0, 1, rng))
	if int(_items.call("free_slots", peer_id)) < kit.size():
		return  # a full bag waits for room; the kit is handed out on a later visit
	var equipment: Object = _items.call("part", EQUIPMENT)
	for gear: Dictionary in kit:
		_items.call("add_gear", peer_id, gear)
		if equipment != null:
			var slots: Array = _items.call("bag_of", peer_id)["slots"]
			for index in range(slots.size() - 1, -1, -1):
				if slots[index].get("gear") == gear:
					equipment.call("equip", peer_id, index)
					break
	record["given"] = true
	_items.call("commit", peer_id)
	if equipment != null:
		equipment.call("items_joined", peer_id)  # sends what is worn and counts it in combat
