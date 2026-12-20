extends RefCounted
## Items: Potions, a sub-module of `items`. Using a Heal Potion or a Mana Potion from the bag
## works through combat: the potion restores 60 at once and 0.4 a second for 10 seconds, and
## drinking again restarts the 10 seconds. A potion is only used up when it worked (a dead player
## or a missing combat module keeps it).
##
## An item with use "heal_potion" or "mana_potion" is a potion; the definitions live in the
## parent's settings. Switched off, potions stay in the bag and cannot be used.

var _core: Object
var _combat: Object
var _id: String = ""


func module_start(context: Dictionary) -> Variant:
	_core = context["services"].get_service("items.core")
	if _core == null:
		return "the items module is not running"
	_combat = context["services"].get_service("combat.core")
	_id = str(context["id"])
	_core.call("add_part", _id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _core != null:
		_core.call("remove_part", _id)
	_core = null
	_combat = null


## Hook for the parent: null when the item is not a potion, true when it was drunk, otherwise a reason.
func items_use(peer_id: int, _item: Dictionary, def: Dictionary) -> Variant:
	var kind := str(def.get("use", ""))
	if kind != "heal_potion" and kind != "mana_potion":
		return null
	if _combat == null:
		return "unavailable"
	var method := "use_heal_potion" if kind == "heal_potion" else "use_mana_potion"
	for part: Object in _combat.get("parts").values():
		if part.has_method(method):
			return true if float(part.call(method, peer_id)) > 0.0 else "unavailable"
	return "unavailable"
