extends RefCounted
## Colors, frames and small widgets for the messenger windows. With the app's game style
## (`iron`) they use the in-game iron look, so the messenger matches the HUD; without it they
## follow the player's chosen theme.

var appearance
## The app's game style (scripts/screens/game_style.gd), or null for the theme look.
var iron
## How many app units one screen pixel covers. The app is laid out in a large virtual
## space that is shrunk to fit phones, so messenger sizes are given in screen pixels
## and multiplied by this to look the same size everywhere.
var zoom := 1.0


func _init(appearance_service, screen_zoom := 1.0, game_style = null) -> void:
	appearance = appearance_service
	zoom = clampf(screen_zoom, 1.0, 4.0)
	iron = game_style


## A flat box in the iron look.
func _iron_box(fill: Color, edge: Color, radius := 3) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(maxi(1, px(1.5)))
	box.set_corner_radius_all(px(radius))
	box.set_content_margin_all(px(5))
	return box


## A size in screen pixels converted to app units.
func px(value: float) -> int:
	return int(round(value * zoom))


## The window frame: themed panel colour with an accent border.
func frame_style() -> StyleBoxFlat:
	if iron != null:
		var framed := _iron_box(Color(iron.IRON, 0.96), iron.EDGE)
		framed.set_content_margin_all(0)
		framed.shadow_color = Color(0, 0, 0, 0.6)
		framed.shadow_size = px(8)
		return framed
	var box := StyleBoxFlat.new()
	box.bg_color = appearance.token("panel")
	box.border_color = appearance.accent()
	box.set_border_width_all(maxi(1, px(1.5)))
	box.set_corner_radius_all(px(8))
	return box


## The title bar: a darker accent with rounded top corners only.
func title_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = iron.IRON_LIT if iron != null else appearance.accent().darkened(0.35)
	if iron != null:
		box.border_color = iron.EDGE_LIT
		box.border_width_bottom = maxi(1, px(1.5))
	box.set_corner_radius_all(px(6))
	box.corner_radius_bottom_left = 0
	box.corner_radius_bottom_right = 0
	box.content_margin_left = px(8)
	box.content_margin_right = px(4)
	box.content_margin_top = px(4)
	box.content_margin_bottom = px(4)
	return box


## A bordered themed box for lists, logs and buttons. `radius` is in screen pixels.
func card_style(radius := 5) -> StyleBoxFlat:
	if iron != null:
		return _iron_box(Color("#0b0c0e"), Color("#4a453e"), mini(radius, 3))
	var box := StyleBoxFlat.new()
	box.bg_color = appearance.token("card")
	box.border_color = appearance.token("border")
	box.set_border_width_all(1)
	box.set_corner_radius_all(px(radius))
	box.set_content_margin_all(px(5))
	return box


## A tab: raised (card colour, accent border) when selected, flat otherwise.
func tab_style(selected: bool) -> StyleBoxFlat:
	if iron != null:
		return _iron_box(Color("#3a2f1c") if selected else iron.IRON_LIT, iron.EDGE_LIT if selected else iron.EDGE)
	var box := StyleBoxFlat.new()
	box.bg_color = appearance.token("card") if selected else appearance.token("panel")
	box.border_color = appearance.accent() if selected else appearance.token("border")
	box.set_border_width_all(1)
	box.corner_radius_top_left = px(5)
	box.corner_radius_top_right = px(5)
	box.set_content_margin_all(px(5))
	return box


## The theme's normal text colour.
func text_color() -> Color:
	return iron.TEXT if iron != null else appearance.token("text")


## The theme's quiet text colour, for headings and hints.
func muted_color() -> Color:
	return iron.MUTED if iron != null else appearance.token("muted")


## The theme's highlight colour, for your own name and unread items.
func highlight_color() -> Color:
	return iron.TITLE if iron != null else appearance.token("highlight")


## The accent colour: iron amber, or the theme's accent.
func accent_color() -> Color:
	return iron.ACCENT if iron != null else appearance.accent()


## Text drawn on the accent colour.
func on_accent_color() -> Color:
	return iron.SHADOW if iron != null else appearance.token("on_accent")


## Fixed colours (not themed): green online, amber away, accent for unread, grey for offline and anything else.
func status_color(state: String) -> Color:
	match state:
		"online": return Color("#4fd18b")
		"away": return Color("#f0b84a")
		"unread": return iron.ACCENT if iron != null else appearance.accent()
	return Color("#7d8a93")


## A small filled circle in the status color. Offline is an outline only.
func status_dot(state: String) -> ImageTexture:
	var size := px(12)
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size / 2.0 - 0.5, size / 2.0 - 0.5)
	var color := status_color(state)
	for x in size:
		for y in size:
			var distance := Vector2(x, y).distance_to(center)
			if distance <= size * 0.39 and (state != "offline" or distance >= size * 0.25):
				image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)


## A themed button that calls `action` when pressed.
func button(text: String, action: Callable) -> Button:
	var item := Button.new()
	item.text = text
	item.add_theme_font_size_override("font_size", px(12))
	if iron != null:
		iron.button(item, true)
	else:
		item.add_theme_color_override("font_color", text_color())
		item.add_theme_stylebox_override("normal", card_style())
	item.pressed.connect(action)
	return item


## A themed label. `size` is in screen pixels; `muted` uses the quiet colour.
func label(text: String, size := 12, muted := false) -> Label:
	var item := Label.new()
	item.text = text
	item.add_theme_font_size_override("font_size", px(size))
	item.add_theme_color_override("font_color", muted_color() if muted else text_color())
	return item


## Applies the theme to a list: card background, accent selection, no guide lines.
func style_list(list: ItemList) -> void:
	list.add_theme_stylebox_override("panel", card_style())
	list.add_theme_color_override("font_color", text_color())
	list.add_theme_color_override("font_selected_color", iron.TITLE if iron != null else appearance.token("on_accent"))
	list.add_theme_color_override("guide_color", Color.TRANSPARENT)
	var selected := StyleBoxFlat.new()
	selected.bg_color = Color("#3a2f1c") if iron != null else appearance.accent()
	selected.set_corner_radius_all(px(3))
	list.add_theme_stylebox_override("selected", selected)
	list.add_theme_stylebox_override("selected_focus", selected)
	list.add_theme_font_size_override("font_size", px(13))
