extends RefCounted
## A part of `appearance` that shows something worn. It listens to the items module (as one of its
## parts) and to equipment changes; each part says what of the worn gear it shows in shown(worn).

var _looks
var _items
var _events
var _id := ""


func module_start(context: Dictionary) -> Variant:
	_looks = context["services"].get_service("appearance.core")
	_items = context["services"].get_service("items.core")
	if _looks == null or _items == null:
		return "the appearance and items modules are required"
	_id = str(context["id"])
	_events = context.get("events")
	_items.add_part(_id, self)
	if _events != null:
		_events.subscribe(_id, "items.worn_changed", func(_topic, payload): _looks.refresh(int(payload.get("peer", -1))))
	_looks.add_part(_id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _events != null:
		_events.unsubscribe_owner(_id)
	if _items != null:
		_items.remove_part(_id)
	if _looks != null:
		_looks.remove_part(_id)
	_looks = null
	_items = null


## A bag was opened, so what is worn can be read now.
func items_joined(peer_id: int) -> void:
	_looks.refresh(peer_id)


func look_extras(peer_id: int) -> Dictionary:
	var equipment: Object = _items.part("items-equipment")
	if equipment == null or not _items.peers().has(peer_id):
		return {}
	return shown(equipment.worn_of(peer_id))


## What of the worn gear (slot -> gear) this part adds to the look; each part has its own.
func shown(_worn: Dictionary) -> Dictionary:
	return {}
