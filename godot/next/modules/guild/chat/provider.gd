extends RefCounted
## Guild chat (client), a part of the Guild panel: the CHAT tab, with the latest lines and a box to
## write in. Lines also go to the HUD chat as the "Guild" channel. It only uses the panel's
## contracts: the "guild.tab.chat" UI slot and the "guild.message" / "guild.send" events.

const SLOT := "guild.tab.chat"
const KEEP_LINES := 40

## The latest lines: [{"from","rank","text"}], oldest first.
var lines: Array = []
var _events
var _body: VBoxContainer
var _log: VBoxContainer
var _look


func module_enable(manager) -> bool:
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
		manager.register_ui("guild-chat", SLOT, func(_context): return {"title": "CHAT", "fill": fill})
	return true


func module_disable(_manager) -> bool:
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	_body = null
	lines.clear()
	return true


## Builds the tab in `body`: the log, then the box and SEND.
func fill(body: VBoxContainer, look) -> void:
	_body = body
	_look = look
	_log = VBoxContainer.new()
	_log.name = "GuildChatLog"
	_log.add_theme_constant_override("separation", 4)
	body.add_child(_log)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	body.add_child(row)
	var field := LineEdit.new()
	field.name = "GuildChatField"
	field.placeholder_text = "Write to your guild"
	field.max_length = 160
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.y = 44
	look.field(field)
	row.add_child(field)
	var send_line := func() -> void:
		if not field.text.strip_edges().is_empty() and _events != null:
			_events.publish("guild.send", {"message": {"op": "chat", "text": field.text}})
			field.clear()
	field.text_submitted.connect(func(_text): send_line.call())
	var button := Button.new()
	button.text = "SEND"
	button.custom_minimum_size = Vector2(120, 44)
	button.focus_mode = Control.FOCUS_NONE
	look.button(button)
	button.pressed.connect(send_line)
	row.add_child(button)
	_render()


func _on_event(topic: String, payload: Dictionary) -> void:
	if topic != "guild.message" or str(payload.get("op", "")) != "chat":
		return
	var line := {"from": str(payload.get("from", "")), "rank": str(payload.get("rank", "")), "text": str(payload.get("text", ""))}
	lines.append(line)
	while lines.size() > KEEP_LINES:
		lines.pop_front()
	_events.publish("chat.line", {"channel": "Guild", "text": "%s: %s" % [line["from"], line["text"]]})
	_render()


func _render() -> void:
	if not is_instance_valid(_log):
		return
	for child in _log.get_children():
		child.queue_free()
	if lines.is_empty():
		var none := Label.new()
		none.text = "No guild chat yet."
		_look.label(none, "muted")
		_log.add_child(none)
		return
	for line: Dictionary in lines:
		var label := Label.new()
		label.text = "%s: %s" % [line["from"], line["text"]]
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_look.label(label, "title" if line["rank"] == "leader" else "text")
		_log.add_child(label)
