extends RefCounted
## Items: Rarity, a sub-module of `items`. Gives every item a rarity (white, light green, blue, red,
## purple) and a Battle Power (BP) number the way the browser game's equipment rules do:
##   BP = rarity (Common 1, Uncommon 2, Rare 3, Legendary 4, Mythic 5)
##      + enhancement (+1 each, up to +12)
##      + sockets (3 each, at most 2)
##      + greater affixes (2 each)
## It adds "rarity", "color" and "bp" to the client's view of an item. Rules the original did not
## record (set bonuses, gem ranks, level BP) are left out until they are confirmed.
##
## Switched off, items have no rarity colour or BP in their view.

const TABLE := {
	"common": {"bp": 1, "color": "#ffffff"},
	"uncommon": {"bp": 2, "color": "#8fe388"},
	"rare": {"bp": 3, "color": "#4aa3ff"},
	"legendary": {"bp": 4, "color": "#ff4a4a"},
	"mythic": {"bp": 5, "color": "#b25cff"},
}
const MAX_ENHANCE: int = 12
const MAX_SOCKETS: int = 2
const SOCKET_BP: int = 3
const GA_BP: int = 2

var _core: Object
var _id: String = ""


func module_start(context: Dictionary) -> Variant:
	_core = context["services"].get_service("items.core")
	if _core == null:
		return "the items module is not running"
	_id = str(context["id"])
	_core.call("add_part", _id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _core != null:
		_core.call("remove_part", _id)
	_core = null


## The rarity an item has: its own, else its definition's, else common.
static func rarity_of(item: Dictionary, def: Dictionary) -> String:
	var name := str(item.get("rarity", def.get("rarity", "common")))
	return name if TABLE.has(name) else "common"


## Battle Power of one item.
static func battle_power(item: Dictionary, def: Dictionary) -> int:
	var rarity := rarity_of(item, def)
	return int(TABLE[rarity]["bp"]) + clampi(int(item.get("enhance", 0)), 0, MAX_ENHANCE) \
		+ SOCKET_BP * clampi(int(item.get("sockets", 0)), 0, MAX_SOCKETS) + GA_BP * clampi(int(item.get("ga", 0)), 0, 5)


## Hook for the parent: the extra fields of an item's view.
func items_describe(item: Dictionary, def: Dictionary) -> Dictionary:
	var rarity := rarity_of(item, def)
	return {"rarity": rarity, "color": TABLE[rarity]["color"], "bp": battle_power(item, def)}
