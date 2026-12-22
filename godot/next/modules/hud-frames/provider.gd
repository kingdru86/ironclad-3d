extends RefCounted
## HUD Frames (client), a UI theme. Dresses the core HUD in the gothic iron art: a chained iron
## frame over the hotbar whose ten openings sit on the slots, a chained ring with a skull on the
## life and mana orbs and a skull plate on the MENU button. It only paints over the HUD the core already built; it moves nothing.
## Through the "game.style" UI slot it also gives every in-game button the iron plate, and any
## panel or item cell its frame when `art/panel_frame.png` or `art/slot_frame.png` is supplied,
## through "game.logo" the title screen's logo when `art/title_logo.png` is supplied, and through
## "game.backdrop" the still pictures behind the title and menus (`art/title_background.png`,
## `art/menu_background.png`) once they are supplied.
## Switched off (or missing art), the plain HUD comes back exactly as it was.

const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const ART := "res://modules/hud-frames/art/%s.png"
## The ring's hole is 84% of its art, the same as the orb's glass, so it is drawn a little wider
## than the orb to sit on the orb's rim.
const ORB_FRAME_SCALE := 1.06
## The hotbar art (at its source size, 2048 x 256): its openings are 190 px apart and the first
## one is centred 169 px from the left edge and 127.5 px from the top.
const BAR_ART_PITCH := 190.0
const BAR_ART_FIRST := Vector2(169.0, 127.5)
const BAR_ART_SIZE := Vector2(2048.0, 256.0)
## Where the MENU plate stretches, in its own pixels.
const BUTTON_MARGIN := Vector4(22, 18, 22, 19)
## Where optional panel and cell frames stretch (9-slice margins, in their own pixels).
const PANEL_MARGIN := Vector4(48, 48, 48, 48)
const SLOT_MARGIN := Vector4(12, 12, 12, 12)
## How each button state tints the plate.
const PLATE_TINT := {"button": Color(1, 1, 1), "button_hover": Color(1.25, 1.15, 1.0),
	"button_pressed": Color(0.75, 0.7, 0.65), "button_disabled": Color(0.5, 0.5, 0.5)}
const TAG := "hud_frames"

var _bar: Control
## Nodes this module added and styles it replaced: [node, override name, old stylebox or null].
var _added: Array = []
var _replaced: Array = []
var _textures: Dictionary = {}
## [signal, callable] pairs this module connected, so switching off disconnects them.
var _hooks: Array = []


func module_enable(manager) -> bool:
	if manager != null and manager.has_method("register_ui"):
		manager.register_ui("hud-frames", "game.style", game_style)
		manager.register_ui("hud-frames", "game.logo", func(_context): return art("title_logo"))
		manager.register_ui("hud-frames", "game.backdrop", backdrop_art)
	return true


## The "game.backdrop" slot: the still picture behind the title ("title") or the other screens
## before the game ("menu", which falls back to the title picture), or null.
func backdrop_art(context: Dictionary) -> Variant:
	if str(context.get("screen", "")) == "menu" and art("menu_background") != null:
		return art("menu_background")
	return art("title_background")


## The "game.style" slot: art for an in-game UI role, or null to keep the plain look.
func game_style(context: Dictionary) -> Variant:
	var role := str(context.get("role", ""))
	if PLATE_TINT.has(role) and art("button_plate") != null:
		var plate := _plate_style(art("button_plate"), BUTTON_MARGIN)
		plate.modulate_color = PLATE_TINT[role]
		plate.content_margin_left = 18
		plate.content_margin_right = 18
		return plate
	if role in ["panel", "window"] and art("panel_frame") != null:
		var frame := _plate_style(art("panel_frame"), PANEL_MARGIN)
		frame.set_content_margin_all(20)
		return frame
	if role == "slot" and art("slot_frame") != null:
		return _plate_style(art("slot_frame"), SLOT_MARGIN)
	return null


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
	var frame := art("hotbar_frame")
	if frame != null:
		var old: StyleBox = bar.get_theme_stylebox("panel")
		var empty := StyleBoxEmpty.new()
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			empty.set_content_margin(side, old.get_content_margin(side) if old != null else 8.0)
		_restyle(bar, "panel", empty)
		var well := StyleBoxFlat.new()
		well.bg_color = Color("#0d0b0a")
		for slot: Control in app.hotbar_slots:
			for state in ["normal", "hover", "pressed"]:
				_restyle(slot, state, well)
		# A plain holder: the bar lays it over the slot row, and the frame inside it is free to
		# reach past the row's edges.
		var holder := Control.new()
		holder.name = TAG
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(holder)
		_added.append(holder)
		var art_rect := TextureRect.new()
		art_rect.texture = frame
		art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art_rect.stretch_mode = TextureRect.STRETCH_SCALE
		holder.add_child(art_rect)
		var fit := func(): _fit_bar_frame(art_rect, app.hotbar_slots)
		var row: Container = app.hotbar_slots[0].get_parent()
		for hook: Signal in [bar.resized, row.sort_children]:
			hook.connect(fit)
			_hooks.append([hook, fit])
		fit.call()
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


## Scales and places the hotbar art so each of its ten openings sits on a slot. The art's holder
## covers the slot row, so slot positions are already in its frame of reference.
static func _fit_bar_frame(art_rect: TextureRect, slots: Array) -> void:
	if not is_instance_valid(art_rect) or slots.size() < 2 or not is_instance_valid(slots[0]):
		return
	var first: Control = slots[0]
	var pitch: float = slots[1].position.x - first.position.x
	if pitch <= 0.0:
		var row: Control = first.get_parent()
		pitch = first.custom_minimum_size.x + float(row.get_theme_constant("separation"))
	var scale := pitch / BAR_ART_PITCH
	var slot_size: Vector2 = first.size if first.size.x > 0.0 else first.custom_minimum_size
	var centre: Vector2 = first.position + slot_size * 0.5
	art_rect.size = BAR_ART_SIZE * scale
	art_rect.position = centre - BAR_ART_FIRST * scale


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
	for hook in _hooks:
		# The HUD may already be gone (leaving the game), taking its signals with it.
		if is_instance_valid(hook[0].get_object()) and hook[0].is_connected(hook[1]):
			hook[0].disconnect(hook[1])
	_hooks.clear()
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
