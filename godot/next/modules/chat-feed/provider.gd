extends RefCounted
## Chat feed (client): a small text log at the bottom-left that is almost invisible until a
## new line arrives. Other modules send lines on the event bus:
##   topic "chat.line", payload {"channel": "World", "text": "..."}
## Lines survive screen changes; only the last few are shown. Display only.

const Model := preload("res://modules/chat-feed/feed_model.gd")
const ScreenIds := preload("res://scripts/screens/screen_ids.gd")

var lines: Array = []
var _newest_ms := 0
var _events
var _root: Control
var _panel: ColorRect
var _box: VBoxContainer


func module_enable(manager) -> bool:
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
	return true


func module_disable(_manager) -> bool:
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	_clear()
	return true


func _on_event(topic: String, payload: Dictionary) -> void:
	if topic == "chat.line":
		add_line(str(payload.get("channel", "System")), str(payload.get("text", "")))


func add_line(channel: String, text: String, now_ms := -1) -> void:
	if text.is_empty():
		return
	lines.append({"channel": channel, "text": text.left(160)})
	lines = Model.trimmed(lines)
	_newest_ms = Time.get_ticks_msec() if now_ms == -1 else now_ms
	if _box != null:
		_redraw_lines()


func app_tick(_delta: float, app) -> void:
	if app.screen != ScreenIds.Screen.GAME:
		_clear()
		return
	if _root == null:
		_build(app.ui)
	_root.position = Model.spot(_root.get_viewport_rect().size)
	var alpha := Model.alpha_for((Time.get_ticks_msec() - _newest_ms) / 1000.0)
	_root.modulate.a = alpha
	_panel.color.a = (alpha - Model.IDLE_ALPHA) * 0.4


func _build(layer: Node) -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.custom_minimum_size = Vector2(Model.WIDTH, Model.HEIGHT)
	layer.add_child(_root)
	_panel = ColorRect.new()
	_panel.color = Color(0.05, 0.1, 0.16, 0.0)
	_panel.size = Vector2(Model.WIDTH, Model.HEIGHT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_panel)
	_box = VBoxContainer.new()
	_box.size = Vector2(Model.WIDTH, Model.HEIGHT)
	_box.alignment = BoxContainer.ALIGNMENT_END
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_box)
	_redraw_lines()


func _redraw_lines() -> void:
	for child in _box.get_children():
		child.queue_free()
	for line in lines:
		var label := Label.new()
		label.text = "[%s] %s" % [line["channel"], line["text"]]
		label.clip_text = true
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_color", Color(Model.color_for(line["channel"])))
		label.add_theme_color_override("font_outline_color", Color("#0d2437"))
		label.add_theme_constant_override("outline_size", 4)
		_box.add_child(label)


func _clear() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
		_box = null
