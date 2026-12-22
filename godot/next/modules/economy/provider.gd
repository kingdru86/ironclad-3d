extends RefCounted
## Economy (client), a parent module: the City panel, opened from MENU > CITY. It shows the city
## treasury (its gold and what came in lately) and a tab for each economy part.
##
## It talks to the server's "economy" channel and passes everything on through the event bus, so
## parts never touch the network:
##   economy.message {...}         every message from the server (parts pick their own ops)
##   economy.send {"message": {}}  a part asks for a message to be sent to the server
## Parts add a tab through the UI slot "economy.tab.<id>", which returns
## {"title": String, "fill": Callable(body: VBoxContainer, look)}; `fill` builds the tab's content
## (look is the app's in-game style) and may rebuild it whenever its messages arrive.
## It adds MENU > CITY through the core's "hud.menu.economy" slot. Switched off, the entry is gone.

const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const HudLayout := preload("res://scripts/screens/hud_layout.gd")
const CHANNEL := "economy"
const PANEL_SIZE := Vector2(560, 560)
## What a refusal from the server means, for the panel's status line.
const REASONS := {
	"busy": "One moment.",
	"op": "The city cannot do that.",
	"gone": "That item is no longer on the shelf.",
	"not_yours": "Only its owner can buy that back for now.",
	"gold": "You do not have enough gold.",
	"full": "Your bag is full.",
	"unavailable": "The city is not available right now.",
}

var balance := 0
var recent: Array = []
var gold := 0
var panel: PanelContainer
var tab := "treasury"
var world_override = null
var _manager
var _events
var _app
var _world
var _session := -1
var _body: VBoxContainer
var _header: Label
var _status: Label
var _tabs: HBoxContainer


func module_enable(manager) -> bool:
	_manager = manager
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
		manager.register_ui("economy", "hud.menu.economy", func(_context): return {"title": "CITY", "open": open_panel})
	return true


func module_disable(_manager_arg) -> bool:
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	close_panel()
	if _world != null:
		_world.unlisten(CHANNEL)
		_world = null
	_session = -1
	return true


func app_tick(_delta: float, app) -> void:
	_app = app
	var world = _world_provider()
	if world != _world:
		if _world != null:
			_world.unlisten(CHANNEL)
		_world = world
		if _world != null:
			_world.listen(CHANNEL, _message)
	if _world == null or app.screen != ScreenIds.Screen.GAME or not _world.is_online():
		_session = -1
		close_panel()
		return
	if _session != _world.session:
		_session = _world.session
		_world.send(CHANNEL, {"op": "join"})


func _world_provider():
	if world_override != null:
		return world_override
	if _app == null or _app.module_manager.get_state("world-network") != "enabled":
		return null
	return _app.module_manager.modules.get("world-network", {}).get("provider")


func _message(message: Dictionary) -> void:
	match str(message.get("op", "")):
		"treasury":
			balance = maxi(int(message.get("balance", 0)), 0) if _number(message.get("balance")) else 0
			recent = (message.get("recent", []) as Array).filter(func(row): return row is Dictionary) if message.get("recent") is Array else []
			_refresh_header()
			if tab == "treasury":
				_fill_treasury()
		"denied":
			say(str(REASONS.get(str(message.get("reason", "")), "Refused.")))
	if _events != null:
		_events.publish("economy.message", message.duplicate(true))


func _on_event(topic: String, payload: Dictionary) -> void:
	if topic == "economy.send" and payload.get("message") is Dictionary:
		send(payload["message"])
	elif topic == "items.bag":
		gold = int(payload.get("gold", 0)) if _number(payload.get("gold")) else 0
		_refresh_header()


## Sends a message to the server's economy channel. False while not in the world.
func send(message: Dictionary) -> bool:
	if _world == null or not _world.is_online():
		return false
	return _world.send(CHANNEL, message)


# --- the panel ------------------------------------------------------------------

## Opens the City panel (or closes it when it is open). True when it opened.
func open_panel() -> bool:
	if is_instance_valid(panel):
		close_panel()
		return false
	if _app == null or _app.screen != ScreenIds.Screen.GAME or not is_instance_valid(_app.game_screens.game_hud):
		return false
	var look = _app.game_style
	var hud: Control = _app.game_screens.game_hud
	var view: Vector2 = hud.get_viewport_rect().size
	# Centred across the screen and kept above the hotbar and orbs.
	var floor_y: float = HudLayout.bottom_top(view) - HudLayout.GAP
	var size := Vector2(minf(PANEL_SIZE.x, view.x - 24.0), minf(PANEL_SIZE.y, floor_y - 12.0))
	panel = PanelContainer.new()
	panel.name = "CityPanel"
	panel.position = Vector2(floorf((view.x - size.x) * 0.5), maxf(12.0, floorf((floor_y - size.y) * 0.5)))
	panel.custom_minimum_size = size
	panel.size = size
	panel.z_index = 45
	look.window(panel, 18)
	hud.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var title := Label.new()
	title.text = "FOUNDRY CITY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_font_override("font", look.title_font(4))
	look.label(title, "title", 4)
	column.add_child(title)
	_header = Label.new()
	_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	look.label(_header, "text")
	column.add_child(_header)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 8)
	_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_body = VBoxContainer.new()
	_body.name = "Body"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	look.label(_status, "accent")
	column.add_child(_status)
	var close := Button.new()
	close.text = "CLOSE"
	close.custom_minimum_size = Vector2(160, 48)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.focus_mode = Control.FOCUS_NONE
	look.button(close)
	close.pressed.connect(close_panel)
	column.add_child(close)
	_refresh_header()
	send({"op": "treasury"})
	select(tab if tab == "treasury" or _manager.has_ui("economy.tab." + tab) else "treasury")
	return true


func close_panel() -> void:
	if is_instance_valid(panel):
		panel.queue_free()
	panel = null
	_body = null


## Shows tab `id`: "treasury" (this module's own) or a part's tab.
func select(id: String) -> void:
	if not is_instance_valid(panel):
		return
	tab = id
	say("")
	_build_tabs()
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	if id == "treasury":
		_fill_treasury()
		return
	var entry: Variant = _manager.build_ui("economy.tab." + id, {}) if _manager != null else null
	if entry is Dictionary and entry.get("fill") is Callable:
		entry["fill"].call(_body, _app.game_style)


## A short line under the panel's content (refusals, purchases).
func say(text: String) -> void:
	if is_instance_valid(_status):
		_status.text = text


func _build_tabs() -> void:
	for child in _tabs.get_children():
		child.queue_free()
	var entries := [["treasury", "TREASURY"]]
	for slot: String in (_manager.ui_slots("economy.tab.") if _manager != null else []):
		var entry: Variant = _manager.build_ui(slot, {})
		if entry is Dictionary and not str(entry.get("title", "")).is_empty():
			entries.append([slot.trim_prefix("economy.tab."), str(entry["title"]).left(14)])
	for pair: Array in entries:
		var button := Button.new()
		button.name = "Tab_" + pair[0]
		button.text = pair[1]
		button.custom_minimum_size = Vector2(130, 44)
		button.focus_mode = Control.FOCUS_NONE
		_app.game_style.tab(button, pair[0] == tab)
		button.pressed.connect(select.bind(pair[0]))
		_tabs.add_child(button)


func _refresh_header() -> void:
	if is_instance_valid(_header):
		_header.text = "City treasury: %d gold     Your gold: %d" % [balance, gold]


func _fill_treasury() -> void:
	if not is_instance_valid(_body):
		return
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var look = _app.game_style
	var intro := Label.new()
	intro.text = "Gold the city earns pays for its guards, repairs and events."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	look.label(intro, "muted", 2)
	_body.add_child(intro)
	if recent.is_empty():
		var none := Label.new()
		none.text = "Nothing has come in yet."
		look.label(none, "text")
		_body.add_child(none)
		return
	var now := int(Time.get_unix_time_from_system())
	for row: Dictionary in recent:
		var amount := int(row.get("amount", 0)) if _number(row.get("amount")) else 0
		var line := Label.new()
		line.text = "%s%d   %s   %s   %s" % ["+" if amount >= 0 else "", amount, str(row.get("source", "")),
			str(row.get("note", "")), ago(now - (int(row.get("at", now)) if _number(row.get("at")) else now))]
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		look.label(line, "good" if amount >= 0 else "danger")
		_body.add_child(line)


## "just now", "5m ago", "3h ago", "2d ago".
static func ago(seconds: int) -> String:
	if seconds < 60:
		return "just now"
	if seconds < 3600:
		return "%dm ago" % (seconds / 60)
	if seconds < 86400:
		return "%dh ago" % (seconds / 3600)
	return "%dd ago" % (seconds / 86400)


static func _number(value: Variant) -> bool:
	return value is int or value is float
