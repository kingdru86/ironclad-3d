extends VBoxContainer
## A panel for the community's right rail that a module fills from one server route: a title,
## then whatever `fill` draws from the reply. Modules build it for their "hub.rail.*" slot:
##
##   var section := RailSection.make("SERVER", "/v1/status/summary", context, func(reply, box): ...)
##
## It asks once when shown (and again on `refresh()`), and redraws when that route answers.
## Replies that are not ok show the server's message in place of the rows.

var title := ""
var path := ""
var context: Dictionary = {}
## Called as fill(reply: Dictionary, section) to add rows (with `row_label` / `row_button`).
var fill: Callable
var _transport
var _rows: VBoxContainer


static func make(heading: String, route: String, from: Dictionary, draw: Callable) -> VBoxContainer:
	var section = load("res://scripts/screens/rail_section.gd").new()
	section.title = heading
	section.path = route
	section.context = from
	section.fill = draw
	return section


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	add_child(row_label(title, 15, "title"))
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 3)
	add_child(_rows)
	_transport = context.get("transport")
	if _transport != null and _transport.has_signal("completed"):
		_transport.completed.connect(_on_reply)
	refresh()


func _exit_tree() -> void:
	if _transport != null and is_instance_valid(_transport) and _transport.completed.is_connected(_on_reply):
		_transport.completed.disconnect(_on_reply)


func refresh() -> void:
	if _transport != null and not str(_transport.get("session_token")).is_empty():
		_transport.call_module(path, {}, HTTPClient.METHOD_GET)


## Adds a row of text. `role` is "title", "text" or "muted" (the game style's label roles).
func row_label(text: String, font_size := 12, role := "text") -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	var style = context.get("style")
	if style != null and style.has_method("label"):
		style.label(label, role, 0)
	if _rows != null and label.text != title:
		_rows.add_child(label)
	return label


## Adds a flat, clickable row (for example a name that opens a profile).
func row_button(text: String, action: Callable, font_size := 12) -> Button:
	var button := Button.new()
	button.text = text
	button.flat = true
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.add_theme_font_size_override("font_size", font_size)
	var style = context.get("style")
	if style != null and "TEXT" in style:
		button.add_theme_color_override("font_color", style.TEXT)
		button.add_theme_color_override("font_hover_color", style.TITLE)
	button.pressed.connect(action)
	_rows.add_child(button)
	return button


func _on_reply(reply: Dictionary) -> void:
	if str(reply.get("path", "")) != path or _rows == null:
		return
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	if not reply.get("ok", false):
		row_label(str(reply.get("error", reply.get("message", "Not available right now."))), 11, "muted")
		return
	fill.call(reply, self)
