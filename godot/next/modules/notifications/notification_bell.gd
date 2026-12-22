extends CanvasLayer
## The bell button and the notification list it opens. Everything shown comes from the server's
## reply; clicking an entry marks it read and takes the player to the place it is about.
## Sizes are given in screen pixels and multiplied by `_zoom`, because the app scales its
## canvas (a phone shows about 1280 app units across 540 pixels).

const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
## The screens the bell shows on: signed-in pages and the game. Title, sign-in and the
## character screens stay clear.
const SHOWN_ON := [ScreenIds.Screen.HOME, ScreenIds.Screen.GAME_SELECT, ScreenIds.Screen.GAME]
const MAX_SHOWN := 50
const MAX_ROW_CHARS := 80
## What each settings checkbox switches on or off: the kinds of notification it covers.
const SETTING_KINDS := {"Friends": ["friend_request", "friend_accept"], "Messages": ["message"], "Comments": ["comment"], "Reactions": ["reaction"]}

var app
var bell: Button
var panel: PanelContainer
var list_box: VBoxContainer
var _items: Array = []
var _muted: Array = []
var _unread := 0
var _zoom := 1.0
var scroll: ScrollContainer
var _checks: Dictionary = {}


## Builds the bell (bottom right, above the messenger launcher) and the hidden panel.
func setup(owner_app) -> void:
	app = owner_app
	layer = 85
	_zoom = _screen_zoom()
	bell = Button.new()
	bell.add_theme_font_size_override("font_size", _px(12))
	bell.focus_mode = Control.FOCUS_NONE
	_dress_button(bell, false)
	bell.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bell.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bell.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bell.offset_right = -_px(10)
	bell.offset_bottom = -_px(56)
	bell.pressed.connect(_toggle_panel)
	add_child(bell)
	_update_bell()
	_build_panel()


## Shows the bell (and its list) only on the screens in SHOWN_ON.
func show_for(screen: int) -> void:
	var on: bool = screen in SHOWN_ON
	bell.visible = on
	if not on:
		panel.visible = false


## Asks the server for the current list.
func refresh() -> void:
	app.remote_auth.call_module("/v1/notifications/list", {}, HTTPClient.METHOD_GET)


## Takes in a /v1/notifications/ reply. A list reply replaces what is shown; after a change
## (read, clear, settings) the list is requested again so the screen matches the server.
func on_reply(result: Dictionary) -> void:
	var path := str(result.get("path", ""))
	if not result.get("ok", false):
		return
	if path == "/v1/notifications/list":
		_items = result["notifications"] if typeof(result.get("notifications")) == TYPE_ARRAY else []
		_muted = result["muted"] if typeof(result.get("muted")) == TYPE_ARRAY else []
		_unread = int(result.get("unread", 0))
		_update_bell()
		if panel.visible:
			_rebuild_list()
	else:
		refresh()


## Shows the unread count on the bell.
func _update_bell() -> void:
	bell.text = "ALERTS (%d)" % _unread if _unread > 0 else "ALERTS"


## Opens the list (the dashboard's Notifications button calls this).
func open_panel() -> void:
	if not panel.visible:
		_toggle_panel()


## Opens or closes the list. Opening asks for fresh data.
func _toggle_panel() -> void:
	panel.visible = not panel.visible
	if panel.visible:
		_rebuild_list()
		refresh()


## The empty panel: heading, two buttons, the scrolling list and the settings row.
func _build_panel() -> void:
	panel = PanelContainer.new()
	var game_style = _game_style()
	if game_style != null:
		game_style.window(panel, _px(14))
	else:
		var frame := StyleBoxFlat.new()
		frame.bg_color = app.appearance.token("panel")
		frame.border_color = app.appearance.accent()
		frame.set_border_width_all(1)
		frame.set_corner_radius_all(_px(6))
		frame.set_content_margin_all(_px(8))
		panel.add_theme_stylebox_override("panel", frame)
	panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -_px(10)
	panel.offset_bottom = -_px(100)
	panel.custom_minimum_size.x = minf(_px(300), app.get_viewport().get_visible_rect().size.x - _px(20))
	panel.visible = false
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", _px(6))
	panel.add_child(column)
	column.add_child(_label("NOTIFICATIONS", 14, "title"))
	var actions := HBoxContainer.new()
	column.add_child(actions)
	actions.add_child(_button("MARK ALL READ", func(): app.remote_auth.call_module("/v1/notifications/read", {"all": true})))
	actions.add_child(_button("CLEAR ALL", func(): app.remote_auth.call_module("/v1/notifications/clear", {"all": true})))
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list_box)
	column.add_child(_label("Tell me about (tap to switch off or on):", 11, "muted"))
	var settings := HBoxContainer.new()
	column.add_child(settings)
	for title in SETTING_KINDS:
		var check := Button.new()
		check.toggle_mode = true
		check.text = title
		check.add_theme_font_size_override("font_size", _px(10))
		_dress_button(check, true)
		check.toggled.connect(func(on: bool): _show_switch(check, title, on); _save_settings())
		settings.add_child(check)
		_checks[title] = check


## Redraws the entries (newest first, at most MAX_SHOWN) and the settings checkboxes.
func _rebuild_list() -> void:
	for child in list_box.get_children():
		child.queue_free()
	if _items.is_empty():
		list_box.add_child(_label("You are all caught up.", 12, "muted"))
	for item in _items.slice(0, MAX_SHOWN):
		if typeof(item) == TYPE_DICTIONARY:
			list_box.add_child(_row(item))
	for title in SETTING_KINDS:
		var on := true
		for kind in SETTING_KINDS[title]:
			on = on and kind not in _muted
		_checks[title].set_pressed_no_signal(on)
		_show_switch(_checks[title], title, on)
	# The list is as tall as its entries, between a minimum and a maximum.
	scroll.custom_minimum_size.y = clampf(maxf(1, _items.size()) * _px(30), _px(60), _px(240))


## Writes "✓ Friends" or "✗ Friends" on a switch button, so its state is clear without colour.
func _show_switch(button: Button, title: String, on: bool) -> void:
	button.text = ("✓ " if on else "✗ ") + title


## One entry as a flat button. Unread entries start with a dot and use the highlight colour.
func _row(item: Dictionary) -> Button:
	var unread: bool = not bool(item.get("read", false))
	var row := Button.new()
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.flat = true
	row.clip_text = true
	row.text = ("● " if unread else "   ") + str(item.get("text", "")).left(MAX_ROW_CHARS)
	row.add_theme_font_size_override("font_size", _px(12))
	row.add_theme_color_override("font_color", _colour("title" if unread else "muted"))
	row.pressed.connect(func(): _open(item))
	return row


## Marks the entry read, closes the list and goes where it points ("friends", "chat:<name>",
## "post:<id>"). A target that is not recognised just marks the entry read.
func _open(item: Dictionary) -> void:
	if not bool(item.get("read", false)):
		app.remote_auth.call_module("/v1/notifications/read", {"ids": [int(item.get("id", 0))]})
	panel.visible = false
	var target := str(item.get("target", ""))
	if target == "friends":
		app.show_friends()
	elif target.begins_with("chat:"):
		_open_chat(target.trim_prefix("chat:"))
	elif target.begins_with("post:"):
		app.show_home()


## Opens the pop-out chat when the messenger module is on, otherwise the built-in messages page.
func _open_chat(friend: String) -> void:
	if app.messenger_active() and app.messenger_desktop != null:
		app.messenger_desktop.open_chat(friend)
	else:
		app.show_messages_to(friend)


## Sends the checkboxes as the list of muted kinds, keeping muted kinds that have no checkbox.
func _save_settings() -> void:
	var covered: Array = []
	var muted: Array = []
	for title in SETTING_KINDS:
		for kind in SETTING_KINDS[title]:
			covered.append(kind)
			if not _checks[title].button_pressed:
				muted.append(kind)
	for kind in _muted:
		if kind not in covered and kind not in muted:
			muted.append(kind)
	app.remote_auth.call_module("/v1/notifications/settings", {"muted": muted})


## A themed label. `colour` is a theme token name ("text", "muted", "highlight").
func _label(text: String, size: int, colour: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", _px(size))
	label.add_theme_color_override("font_color", _colour(colour))
	return label


## A small themed button that calls `action`.
func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", _px(11))
	_dress_button(button, true)
	button.pressed.connect(action)
	return button


## The game's iron look (the app's game style) when the app has one, else null.
func _game_style():
	return app.get("game_style")


## Dresses a button in the game's look; without it, the theme's accent pill.
func _dress_button(button: Button, small: bool) -> void:
	var game_style = _game_style()
	if game_style != null:
		game_style.button(button, small)
		return
	button.add_theme_color_override("font_color", app.appearance.token("on_accent"))
	var box := StyleBoxFlat.new()
	box.bg_color = app.appearance.accent()
	box.set_corner_radius_all(_px(16))
	box.set_content_margin_all(_px(7))
	for state in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, box)


## A text colour: "title", "text" or "muted" in the game's look, else the theme token
## ("highlight" for title).
func _colour(kind: String) -> Color:
	var game_style = _game_style()
	if game_style != null:
		return {"title": game_style.TITLE, "muted": game_style.MUTED}.get(kind, game_style.TEXT)
	return app.appearance.token("highlight" if kind == "title" else kind)


## Converts screen pixels to app units.
func _px(pixels: float) -> int:
	return maxi(1, roundi(pixels * _zoom))


## App units per screen pixel: the visible width of the app canvas over the window width.
func _screen_zoom() -> float:
	var virtual_width: float = app.get_viewport().get_visible_rect().size.x
	return virtual_width / maxf(1.0, float(app.get_viewport().get_window().size.x))
