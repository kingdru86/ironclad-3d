extends CanvasLayer
## The bell button and the notification list it opens. Everything shown comes from the hub's
## store (the server's latest list); choosing an entry hands it to the hub, which marks it read
## and lets a part take the player where it points.
## Sizes are given in screen pixels and multiplied by `_zoom`, because the app scales its
## canvas (a phone shows about 1280 app units across 540 pixels).

const MAX_SHOWN := 50
const MAX_ROW_CHARS := 80

var app
var hub
var bell: Button
var panel: PanelContainer
var list_box: VBoxContainer
var scroll: ScrollContainer
## Where parts add their settings controls, under the list.
var settings_box: VBoxContainer
var _zoom := 1.0


## Builds the bell (bottom right, above the messenger launcher) and the hidden panel, and
## redraws whenever the hub's store changes.
func setup(owner_app, notifications_hub) -> void:
	app = owner_app
	hub = notifications_hub
	layer = 85
	_zoom = _screen_zoom()
	bell = Button.new()
	bell.add_theme_font_size_override("font_size", px(12))
	bell.add_theme_color_override("font_color", app.appearance.token("on_accent"))
	var box := StyleBoxFlat.new()
	box.bg_color = app.appearance.accent()
	box.set_corner_radius_all(px(16))
	box.set_content_margin_all(px(7))
	for state in ["normal", "hover", "pressed"]:
		bell.add_theme_stylebox_override(state, box)
	bell.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bell.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bell.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bell.offset_right = -px(10)
	bell.offset_bottom = -px(56)
	bell.pressed.connect(_toggle_panel)
	add_child(bell)
	_build_panel()
	hub.changed.connect(_on_changed)
	_on_changed()


## Opens the list (the dashboard's Notifications button calls this through the hub).
func open_panel() -> void:
	if not panel.visible:
		_toggle_panel()


## The store changed: the count on the bell, and the list when it is open.
func _on_changed() -> void:
	bell.text = "ALERTS (%d)" % hub.unread if hub.unread > 0 else "ALERTS"
	if panel.visible:
		_rebuild_list()


## Opens or closes the list. Opening asks for fresh data.
func _toggle_panel() -> void:
	panel.visible = not panel.visible
	if panel.visible:
		_rebuild_list()
		hub.request_list()


## The empty panel: heading, two buttons, the scrolling list and the parts' settings.
func _build_panel() -> void:
	panel = PanelContainer.new()
	var frame := StyleBoxFlat.new()
	frame.bg_color = app.appearance.token("panel")
	frame.border_color = app.appearance.accent()
	frame.set_border_width_all(1)
	frame.set_corner_radius_all(px(6))
	frame.set_content_margin_all(px(8))
	panel.add_theme_stylebox_override("panel", frame)
	panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -px(10)
	panel.offset_bottom = -px(100)
	panel.custom_minimum_size.x = minf(px(300), app.get_viewport().get_visible_rect().size.x - px(20))
	panel.visible = false
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", px(6))
	panel.add_child(column)
	column.add_child(label("NOTIFICATIONS", 13, "highlight"))
	var actions := HBoxContainer.new()
	column.add_child(actions)
	actions.add_child(button("MARK ALL READ", func(): hub.mark_read()))
	actions.add_child(button("CLEAR ALL", func(): hub.clear_all()))
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list_box)
	settings_box = VBoxContainer.new()
	settings_box.add_theme_constant_override("separation", px(6))
	column.add_child(settings_box)
	hub.add_settings(settings_box)
	settings_box.visible = settings_box.get_child_count() > 0


## Redraws the entries (newest first, at most MAX_SHOWN).
func _rebuild_list() -> void:
	for child in list_box.get_children():
		child.queue_free()
	if hub.items.is_empty():
		list_box.add_child(label("You are all caught up.", 12, "muted"))
	for item in hub.items.slice(0, MAX_SHOWN):
		if typeof(item) == TYPE_DICTIONARY:
			list_box.add_child(_row(item))
	# The list is as tall as its entries, between a minimum and a maximum.
	scroll.custom_minimum_size.y = clampf(maxf(1, hub.items.size()) * px(30), px(60), px(240))


## One entry as a flat button. Unread entries start with a dot and use the highlight colour.
func _row(item: Dictionary) -> Button:
	var unread: bool = not bool(item.get("read", false))
	var row := Button.new()
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.flat = true
	row.clip_text = true
	row.text = ("● " if unread else "   ") + str(item.get("text", "")).left(MAX_ROW_CHARS)
	row.add_theme_font_size_override("font_size", px(12))
	row.add_theme_color_override("font_color", app.appearance.token("highlight") if unread else app.appearance.token("muted"))
	row.pressed.connect(func(): open(item))
	return row


## Closes the list and hands the entry to the hub (marks it read, then goes where it points).
func open(item: Dictionary) -> void:
	panel.visible = false
	hub.open_entry(item)


## A themed label. `colour` is a theme token name ("text", "muted", "highlight").
func label(text: String, size: int, colour: String) -> Label:
	var item := Label.new()
	item.text = text
	item.add_theme_font_size_override("font_size", px(size))
	item.add_theme_color_override("font_color", app.appearance.token(colour))
	return item


## A small themed button that calls `action`.
func button(text: String, action: Callable) -> Button:
	var item := Button.new()
	item.text = text
	item.add_theme_font_size_override("font_size", px(11))
	item.pressed.connect(action)
	return item


## Converts screen pixels to app units.
func px(pixels: float) -> int:
	return maxi(1, roundi(pixels * _zoom))


## App units per screen pixel: the visible width of the app canvas over the window width.
func _screen_zoom() -> float:
	var virtual_width: float = app.get_viewport().get_visible_rect().size.x
	return virtual_width / maxf(1.0, float(app.get_viewport().get_window().size.x))
