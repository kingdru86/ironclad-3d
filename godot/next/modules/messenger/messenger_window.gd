extends Window
## A themed, draggable window with its own title bar: hide ("–"), maximize and close.
## Messenger windows are embedded in the game, so they float over any screen
## (even the 3D world) and work the same on phones and desktops.
## Subclasses put their content in `body` and call `set_heading`.

signal closed(window)

var style
var body := VBoxContainer.new()
var title_label: Label
var _dragging := false
var _normal_size := Vector2i.ZERO
var _maximized := false
var _closing := false


## Applies the style and creates the frame. `window_size` and `start_position` are in app units.
func setup(messenger_style, title: String, window_size: Vector2i, start_position: Vector2i) -> void:
	style = messenger_style
	borderless = true
	transparent = false
	unresizable = true
	always_on_top = true
	size = window_size
	position = start_position
	_normal_size = window_size
	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_theme_stylebox_override("panel", style.frame_style())
	add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	frame.add_child(column)
	column.add_child(_title_bar(title))
	var padding := MarginContainer.new()
	padding.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "bottom", "top"]:
		padding.add_theme_constant_override("margin_" + side, style.px(5))
	column.add_child(padding)
	body.add_theme_constant_override("separation", style.px(5))
	padding.add_child(body)
	close_requested.connect(close)


## Sets the text in the title bar.
func set_heading(text: String) -> void:
	title_label.text = text


## Closes the window for good: tells the owner (via `closed`), then frees it. Later calls
## before the window is freed (a second click on ✕ or LEAVE) do nothing, so `closed` is
## emitted once. The title bar's "–" button only hides the window; it can be shown again.
func close() -> void:
	if _closing:
		return
	_closing = true
	hide()
	closed.emit(self)
	queue_free()


## The title bar: the heading text plus the hide, maximize and close buttons. Dragging it moves the window.
func _title_bar(title: String) -> PanelContainer:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", style.title_style())
	bar.gui_input.connect(_drag)
	var row := HBoxContainer.new()
	bar.add_child(row)
	title_label = style.label(title, 14)
	title_label.add_theme_color_override("font_color", Color.WHITE)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(title_label)
	row.add_child(_bar_button("–", hide))
	row.add_child(_bar_button("□", _toggle_maximize))
	row.add_child(_bar_button("✕", close))
	return bar


## One small flat title-bar button.
func _bar_button(text: String, action: Callable) -> Button:
	var item := Button.new()
	item.text = text
	item.flat = true
	item.custom_minimum_size = Vector2(maxi(style.px(26), 44), maxi(style.px(22), 36))
	item.add_theme_font_size_override("font_size", style.px(12))
	item.add_theme_color_override("font_color", Color.WHITE)
	item.pressed.connect(action)
	return item


## Moves the window while the left button is held on the title bar, keeping at least part
## of the bar on screen so the window can always be grabbed again.
func _drag(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		grab_focus()
	elif event is InputEventMouseMotion and _dragging:
		var limit: Vector2i = Vector2i(get_parent().get_viewport().get_visible_rect().size)
		position = (position + Vector2i(event.relative)).clamp(Vector2i(-size.x + style.px(50), 0), limit - Vector2i(style.px(50), style.px(30)))


## Fills the visible area, or returns to the size the window had before.
func _toggle_maximize() -> void:
	var area: Vector2i = Vector2i(get_parent().get_viewport().get_visible_rect().size)
	_maximized = not _maximized
	if _maximized:
		_normal_size = size
		position = Vector2i(0, 0)
		size = area
	else:
		size = _normal_size
