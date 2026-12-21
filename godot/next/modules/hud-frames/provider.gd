extends RefCounted
## HUD Frames (client), a UI theme. Dresses the core HUD in the gothic iron art: a skull plate
## behind the hotbar, a square frame on every slot, a chained ring on the life and mana orbs and a
## plate on the MENU button. It only paints over the HUD the core already built; it moves nothing.
## Switched off (or missing art), the plain HUD comes back exactly as it was.

const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const ART := "res://modules/hud-frames/art/%s.png"
## The ring's art is 1.31 times the orb across, so its hole lines up with the orb's glass.
const ORB_FRAME_SCALE := 1.31
## The slot frame's opening is three quarters of the art, so it is drawn a little larger than the slot.
const SLOT_FRAME_SCALE := 1.18
## Where the plates stretch (in their own pixels) and how far the bar plate reaches past the bar.
const BAR_MARGIN := Vector4(34, 32, 34, 33)
const BAR_REACH := Vector2(22, 16)
const BUTTON_MARGIN := Vector4(19, 18, 19, 18)
const TAG := "hud_frames"

var _bar: Control
## Nodes this module added and styles it replaced: [node, override name, old stylebox or null].
var _added: Array = []
var _replaced: Array = []
var _textures: Dictionary = {}


func module_enable(_manager) -> bool:
	return true


func module_disable(_manager) -> bool:
	_undress()
	return true


func app_tick(_delta: float, app) -> void:
	if app.screen != ScreenIds.Screen.GAME or app.hotbar_slots.is_empty() or not is_instance_valid(app.hotbar_slots[0]):
		if _bar != null:
			_undress()
		return
	var bar: Control = app.hotbar_slots[0].get_parent().get_parent()
	if bar == _bar and is_instance_valid(_bar):
		return
	_undress()
	_bar = bar
	_dress(app, bar)


func art(name: String) -> Texture2D:
	if not _textures.has(name):
		var path := ART % name
		_textures[name] = load(path) if ResourceLoader.exists(path) else null
	return _textures[name]


func _dress(app, bar: Control) -> void:
	var plate := art("bar_plate")
	if plate != null:
		var style := _plate_style(plate, BAR_MARGIN)
		style.expand_margin_left = BAR_REACH.x
		style.expand_margin_right = BAR_REACH.x
		style.expand_margin_top = BAR_REACH.y
		style.expand_margin_bottom = BAR_REACH.y
		_restyle(bar, "panel", style)
	var slot_frame := art("slot_frame")
	if slot_frame != null:
		var well := StyleBoxFlat.new()
		well.bg_color = Color("#0d0b0a")
		for slot: Control in app.hotbar_slots:
			for state in ["normal", "hover", "pressed"]:
				_restyle(slot, state, well)
			_overlay(slot, slot_frame, slot.custom_minimum_size, SLOT_FRAME_SCALE)
	var ring := art("orb_frame")
	if ring != null:
		for node in app.ui.find_children("*", "Control", true, false):
			if node.get("title") in ["HP", "MP"] and node.has_method("set_diameter"):
				_overlay(node, ring, Vector2(node.diameter, node.diameter), ORB_FRAME_SCALE)
	var button_plate := art("button_plate")
	if button_plate != null:
		for node in app.ui.find_children("*", "Button", true, false):
			if node.text == "MENU":
				_restyle(node, "normal", _plate_style(button_plate, BUTTON_MARGIN))
				var lit := _plate_style(button_plate, BUTTON_MARGIN)
				lit.modulate_color = Color(1.25, 1.15, 1.0)
				_restyle(node, "hover", lit)
				var down := _plate_style(button_plate, BUTTON_MARGIN)
				down.modulate_color = Color(0.75, 0.7, 0.65)
				_restyle(node, "pressed", down)


func _plate_style(texture: Texture2D, margin: Vector4) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.texture_margin_left = margin.x
	style.texture_margin_top = margin.y
	style.texture_margin_right = margin.z
	style.texture_margin_bottom = margin.w
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style


## Lays `texture` over `node`, `scale` times its size and centred on it, following it if it is
## resized; clicks pass through.
func _overlay(node: Control, texture: Texture2D, base: Vector2, scale: float) -> void:
	var frame := TextureRect.new()
	frame.name = TAG
	frame.texture = texture
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	var reach := base * (scale - 1.0) * 0.5
	frame.offset_left = -reach.x
	frame.offset_top = -reach.y
	frame.offset_right = reach.x
	frame.offset_bottom = reach.y
	node.add_child(frame)
	_added.append(frame)


func _restyle(node: Control, slot: String, style: StyleBox) -> void:
	var old: StyleBox = node.get_theme_stylebox(slot) if node.has_theme_stylebox_override(slot) else null
	_replaced.append([node, slot, old])
	node.add_theme_stylebox_override(slot, style)


## Takes the art off again and puts back every style it replaced.
func _undress() -> void:
	for frame in _added:
		if is_instance_valid(frame):
			frame.queue_free()
	_added.clear()
	for index in range(_replaced.size() - 1, -1, -1):
		var entry: Array = _replaced[index]
		if not is_instance_valid(entry[0]):
			continue
		if entry[2] == null:
			entry[0].remove_theme_stylebox_override(entry[1])
		else:
			entry[0].add_theme_stylebox_override(entry[1], entry[2])
	_replaced.clear()
	_bar = null
