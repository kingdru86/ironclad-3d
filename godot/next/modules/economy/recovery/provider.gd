extends RefCounted
## Economy: Recovery shelf (client). Adds the RECOVERY tab to the City panel: your lost items that
## only you can buy back for now, then the market of other players' unclaimed items, each with its
## price, the time left and a buy button. It only uses the City panel's contracts:
## the "economy.tab.recovery" UI slot, and the "economy.message" / "economy.send" events.

const SLOT := "economy.tab.recovery"

var shelf: Dictionary = {}
var _manager
var _events
var _body: VBoxContainer
var _look
var _note := ""


func module_enable(manager) -> bool:
	_manager = manager
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
		manager.register_ui("economy-recovery", SLOT, func(_context): return {"title": "RECOVERY", "fill": fill})
	return true


func module_disable(_manager_arg) -> bool:
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	_body = null
	return true


## Builds the tab in `body` and asks the server for the shelf.
func fill(body: VBoxContainer, look) -> void:
	_body = body
	_look = look
	_note = ""
	_line("Loading the shelf…", "muted")
	_send({"op": "recovery"})


func _on_event(topic: String, payload: Dictionary) -> void:
	if topic != "economy.message":
		return
	match str(payload.get("op", "")):
		"recovery":
			shelf = payload
			render()
		"recovery_bought":
			_note = "Bought %s for %d gold." % [str(payload.get("name", "an item")), int(payload.get("price", 0))]


func _send(message: Dictionary) -> void:
	if _events != null:
		_events.publish("economy.send", {"message": message})


## Rebuilds the tab from the last shelf the server sent.
func render() -> void:
	if not is_instance_valid(_body):
		return
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	if not _note.is_empty():
		_line(_note, "good")
		_note = ""
	_line("YOUR LOST ITEMS", "title")
	_line("Items left in your death bag come here. Only you can buy them back, until the time runs out.", "muted")
	var mine: Array = shelf.get("mine", []) if shelf.get("mine") is Array else []
	if mine.is_empty():
		_line("Nothing of yours is waiting.", "text")
	for view: Variant in mine:
		if view is Dictionary:
			_row(view, "BUY BACK", "")
	_line("MARKET", "title")
	_line("Other players' unclaimed items. What nobody buys is sold to traders for the city.", "muted")
	var market: Array = shelf.get("market", []) if shelf.get("market") is Array else []
	if market.is_empty():
		_line("The market is empty.", "text")
	for view: Variant in market:
		if view is Dictionary:
			_row(view, "BUY", str(view.get("owner", "")))


func _row(view: Dictionary, action: String, owner: String) -> void:
	var item: Dictionary = view.get("item", {}) if view.get("item") is Dictionary else {}
	var row := HBoxContainer.new()
	row.name = "Listing_%d" % int(view.get("id", 0))
	row.add_theme_constant_override("separation", 10)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var name := Label.new()
	var qty := int(item.get("qty", 1)) if item.get("qty") is int or item.get("qty") is float else 1
	name.text = str(item.get("name", "Item")) + ("  x%d" % qty if qty > 1 else "")
	name.add_theme_font_size_override("font_size", 17)
	if _look != null:
		_look.label(name, "text")
	if str(item.get("color", "")).begins_with("#"):
		name.add_theme_color_override("font_color", Color(str(item["color"])))
	words.add_child(name)
	var detail := Label.new()
	detail.text = "%d gold   •   %s left%s" % [int(view.get("price", 0)), time_left(int(view.get("seconds_left", 0))),
		("   •   lost by " + owner) if not owner.is_empty() else ""]
	if _look != null:
		_look.label(detail, "muted", 2)
	words.add_child(detail)
	var buy := Button.new()
	buy.name = "Buy_%d" % int(view.get("id", 0))
	buy.text = action
	buy.custom_minimum_size = Vector2(130, 48)
	buy.focus_mode = Control.FOCUS_NONE
	if _look != null:
		_look.button(buy)
	buy.pressed.connect(_send.bind({"op": "recovery_buy", "id": int(view.get("id", 0))}))
	row.add_child(buy)
	_body.add_child(row)


func _line(text: String, kind: String) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if kind == "title":
		label.add_theme_font_size_override("font_size", 17)
	if _look != null:
		_look.label(label, kind, 3 if kind == "title" else 2)
	_body.add_child(label)


## "23h 5m", "42m", "under a minute".
static func time_left(seconds: int) -> String:
	if seconds < 60:
		return "under a minute"
	if seconds >= 86400:
		return "%dd %dh" % [seconds / 86400, (seconds % 86400) / 3600]
	if seconds >= 3600:
		return "%dh %dm" % [seconds / 3600, (seconds % 3600) / 60]
	return "%dm" % (seconds / 60)
