extends RefCounted
## Player Plate (client). The top-left plate of the in-game HUD: a round portrait with the level
## on a badge, and beside it the character's Power (Battle Power of what is worn), name, class and
## how many timed effects are on them. Tapping the portrait opens the character sheet.
##
## It only shows what other modules publish, through the event bus:
##   combat.snapshot {"me": {"lvl", "st", ...}}   level and effects (from the combat client)
##   items.worn {"bp"}                             Power (from the items client)
## The portrait comes from the "profile.avatar" UI slot when a module offers it (profile-avatars),
## else the class initial. It asks the core to open the sheet with "hud.open" {"panel": "character"}.
## With any of those modules off, that part simply shows its default.

const Model := preload("res://modules/player-plate/plate_model.gd")
const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const TAG := "PlayerPlate"

var level := 1
var power := 0
var effects := 0
var _events
var _manager
var _app
var _root: Control
var _portrait: Control
var _ring: Control
var _badge: Control
var _badge_label: Label
var _initial: Label
var _avatar: Control
var _rows: Dictionary = {}


func module_enable(manager) -> bool:
	_manager = manager
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
	return true


func module_disable(_manager_arg) -> bool:
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	_clear()
	return true


func _on_event(topic: String, payload: Dictionary) -> void:
	match topic:
		"combat.snapshot":
			var me: Variant = payload.get("me")
			if me is Dictionary:
				level = maxi(int(me.get("lvl", level)), 1)
				effects = Model.effect_count(me.get("st"))
		"items.worn":
			power = int(payload.get("bp", 0))


func app_tick(_delta: float, app) -> void:
	_app = app
	var hud: Variant = app.game_screens.game_hud if app.screen == ScreenIds.Screen.GAME else null
	if hud == null or not is_instance_valid(hud):
		_clear()
		return
	if _root == null or not is_instance_valid(_root) or _root.get_parent() != hud:
		_clear()
		_build(app, hud)
	refresh(app)


## Puts the current numbers on the plate and keeps it placed for the screen size.
func refresh(app) -> void:
	var character: Dictionary = app.characters.active_character
	var view: Vector2 = _root.get_viewport_rect().size
	_place(Model.layout(view))
	_rows["name"].text = Model.name_text(str(character.get("name", "")))
	_rows["power"].text = Model.power_text(power)
	_rows["class"].text = str(app.selected_class)
	_rows["effects"].text = Model.effects_text(effects)
	_badge_label.text = str(level)
	_initial.visible = _avatar == null
	_initial.text = str(app.selected_class).left(1).to_upper()


func _build(app, hud: Control) -> void:
	var look = app.get("game_style")
	_root = Control.new()
	_root.name = TAG
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.z_index = 5
	hud.add_child(_root)
	# The plate first, so the portrait sits over its left end.
	var plate := Control.new()
	plate.name = "Plate"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(plate)
	_rows["power_box"] = _chip(plate, look, Color(0.05, 0.05, 0.06, 0.78), look.EDGE if look else Color("#6b6256"))
	_rows["power"] = _text(_rows["power_box"], look, "title", 15)
	_rows["name_box"] = _chip(plate, look, Color(0.07, 0.075, 0.085, 0.92), look.EDGE_LIT if look else Color("#c9a25d"))
	_rows["name"] = _text(_rows["name_box"], look, "text", 19)
	_rows["info_box"] = _chip(plate, look, Color(0.05, 0.05, 0.06, 0.78), look.EDGE if look else Color("#6b6256"))
	var info := HBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_theme_constant_override("separation", 18)
	_rows["info_box"].add_child(info)
	_rows["class"] = _text(info, look, "good", 15)
	_rows["effects"] = _text(info, look, "accent", 15)
	_rows["plate"] = plate
	# The portrait: a dark disc that clips the picture to a circle, then a bronze ring on top.
	_portrait = Disc.new()
	_portrait.name = "Portrait"
	_portrait.fill = Color("#0b0c0e")
	_portrait.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_portrait.mouse_filter = Control.MOUSE_FILTER_STOP
	_portrait.tooltip_text = "Character"
	_portrait.gui_input.connect(_on_portrait_input)
	_root.add_child(_portrait)
	_initial = Label.new()
	_initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_initial.add_theme_font_size_override("font_size", 40)
	_initial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if look != null:
		look.label(_initial, "title", 4)
	_portrait.add_child(_initial)
	if _manager != null:
		var picture: Variant = _manager.build_ui("profile.avatar", {"account": app.auth.account, "transport": app.remote_auth})
		if picture is Control:
			_avatar = picture
			_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_portrait.add_child(_avatar)
	_ring = Disc.new()
	_ring.fill = Color(0, 0, 0, 0)
	_ring.edge = look.EDGE_LIT if look else Color("#c9a25d")
	_ring.width = 3.0
	_ring.outer = Color("#08090b")
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_ring)
	_badge = Disc.new()
	_badge.name = "Level"
	_badge.fill = Color("#121417")
	_badge.edge = look.EDGE_LIT if look else Color("#c9a25d")
	_badge.width = 2.0
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_badge)
	_badge_label = Label.new()
	_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge_label.add_theme_font_size_override("font_size", 15)
	_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if look != null:
		look.label(_badge_label, "title", 3)
	_badge.add_child(_badge_label)


## A slanted strip for one row of the plate.
func _chip(parent: Control, look, fill: Color, edge: Color) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.border_width_bottom = 2
	style.skew = Vector2(0.35, 0.0)
	style.content_margin_left = 16
	style.content_margin_right = 12
	chip.add_theme_stylebox_override("panel", style)
	parent.add_child(chip)
	return chip


func _text(parent: Control, look, kind: String, font_size: int) -> Label:
	var text := Label.new()
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.add_theme_font_size_override("font_size", font_size)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if look != null:
		look.label(text, kind, 3)
	parent.add_child(text)
	return text


func _place(spots: Dictionary) -> void:
	var s: float = spots["scale"]
	var portrait: Rect2 = spots["portrait"]
	for node: Control in [_portrait, _ring]:
		node.position = portrait.position
		node.size = portrait.size
	_initial.size = portrait.size
	if _avatar != null:
		# A little larger than the disc, so the face fills the circle.
		_avatar.size = portrait.size * 1.18
		_avatar.position = -portrait.size * 0.09
	var badge: Rect2 = spots["badge"]
	_badge.position = badge.position
	_badge.size = badge.size
	_badge_label.size = badge.size
	var plate: Rect2 = spots["plate"]
	_rows["plate"].position = plate.position
	var half := portrait.size.x * 0.5
	for pair in [["power_box", Model.ROW_POWER], ["name_box", Model.ROW_NAME], ["info_box", Model.ROW_INFO]]:
		var area: Rect2 = Model.row_rect(pair[1], s, half)
		var chip: Control = _rows[pair[0]]
		chip.position = area.position
		chip.custom_minimum_size = area.size
		chip.size = area.size


func _on_portrait_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and event.pressed)
	if pressed and _events != null:
		_events.publish("hud.open", {"panel": "character"})


func _clear() -> void:
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
	_root = null
	_avatar = null
	_rows = {}


## A filled circle with an optional ring (and a thin dark line outside it).
class Disc extends Control:
	var fill := Color.BLACK
	var edge := Color(0, 0, 0, 0)
	var outer := Color(0, 0, 0, 0)
	var width := 0.0

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var centre := size * 0.5
		var radius := minf(size.x, size.y) * 0.5
		if fill.a > 0.0:
			draw_circle(centre, radius, fill, true, -1.0, true)
		if width > 0.0:
			if outer.a > 0.0:
				draw_arc(centre, radius - 0.5, 0.0, TAU, 72, outer, 1.5, true)
			draw_arc(centre, radius - width * 0.5 - 1.0, 0.0, TAU, 72, edge, width, true)
