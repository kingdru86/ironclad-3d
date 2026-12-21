extends RefCounted
## Reusable UI building blocks: styles, cards, buttons, fields and captions used by every screen.

const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const PlayerControllerType = preload("res://scripts/player_controller.gd")
const ThirdPersonCameraType = preload("res://scripts/third_person_camera.gd")

var app


func _init(shell) -> void:
	app = shell


var appearance:
	get:
		return app.appearance
	set(value):
		app.appearance = value

var ui: CanvasLayer:
	get:
		return app.ui
	set(value):
		app.ui = value

var content: VBoxContainer:
	get:
		return app.content
	set(value):
		app.content = value


func clear_ui():
	app.friends_page_open = false
	app.chat_peer = ""
	for child in ui.get_children():
		ui.remove_child(child)
		child.queue_free()
	# Screens before the game take the in-game look once they are built (see dress_pregame).
	app.call_deferred("dress_pregame")


func add_version_label():
	var version = Label.new()
	version.text = "v%s  •  DEVELOPMENT" % app.CLIENT_VERSION
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version.add_theme_font_size_override("font_size", 12)
	version.add_theme_color_override("font_color", appearance.color_for("#9eb6c0"))
	version.anchor_left = 1.0
	version.anchor_top = 1.0
	version.anchor_right = 1.0
	version.anchor_bottom = 1.0
	version.offset_left = -220
	version.offset_top = -34
	version.offset_right = -16
	version.offset_bottom = -12
	ui.add_child(version)


func panel_style(color: Color, border: Color) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(3)
	style.set_corner_radius_all(7)
	style.shadow_color = Color(0, 0, 0, 0.55)
	style.shadow_size = 10
	style.set_content_margin_all(22)
	return style


func control_style(color: Color, border: Color, radius := 6, border_width := 2) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(2)
	return style


## Centered account card used by the recovery screens. Sets `content` to its column.
func begin_card(card_size:Vector2):
	clear_ui()
	var root = CenterContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)
	var panel = PanelContainer.new()
	panel.custom_minimum_size = card_size
	panel.add_theme_stylebox_override("panel", panel_style(appearance.color_for("#0d2437ee"), appearance.color_for("#d9a957")))
	root.add_child(panel)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)


func add_message_label() -> Label:
	var label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", appearance.color_for("#ffcf88"))
	content.add_child(label)
	return label


func add_title(text: String, size: int, color:Color):
	var label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	content.add_child(label)


func add_button(text: String, callback: Callable):
	var button = Button.new()
	button.text = text
	button.custom_minimum_size.y = 46
	button.pressed.connect(callback)
	content.add_child(button)


func add_field(placeholder: String, secret := false, text := "", height := 42) -> LineEdit:
	var field = LineEdit.new()
	field.placeholder_text = placeholder
	field.secret = secret
	field.text = text
	field.custom_minimum_size.y = height
	content.add_child(field)
	return field


func add_caption(text: String):
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", appearance.color_for("#c6d5dc"))
	content.add_child(label)


func add_spacer(amount: int):
	var spacer = Control.new()
	spacer.custom_minimum_size.y = amount
	content.add_child(spacer)


func add_social_card(parent:Control, heading: String, body: String, action_text: String):
	var card = PanelContainer.new()
	card.custom_minimum_size.y = 92
	card.add_theme_stylebox_override("panel", control_style(appearance.color_for("#1b2935"), appearance.color_for("#3f5968"), 8, 1))
	parent.add_child(card)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	card.add_child(box)
	var top = HBoxContainer.new()
	box.add_child(top)
	var title = Label.new()
	title.text = heading
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var action = Label.new()
	action.text = action_text
	action.add_theme_font_size_override("font_size", 11)
	action.add_theme_color_override("font_color", appearance.color_for("#75e5d5"))
	top.add_child(action)
	var text = Label.new()
	text.text = body
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_color_override("font_color", appearance.color_for("#c6d5dc"))
	box.add_child(text)


func add_hud_panel(parent:Control, position:Vector2, size:Vector2, title: String, body: String):
	var panel = PanelContainer.new()
	panel.position = position
	panel.custom_minimum_size = size
	panel.add_theme_stylebox_override("panel", panel_style(Color("#0d2437e8"), appearance.color_for("#d9a957")))
	parent.add_child(panel)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)
	var heading = Label.new()
	heading.text = title
	heading.add_theme_font_size_override("font_size", 15)
	heading.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
	box.add_child(heading)
	var label = Label.new()
	label.text = body
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", appearance.color_for("#c6d5dc"))
	box.add_child(label)
