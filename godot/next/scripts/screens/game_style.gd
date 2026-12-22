extends RefCounted
## The in-game UI look, in the gothic iron style of the HUD: dark iron panels with worn bronze
## edges, bone-white text and gold titles. Every in-game panel, button, slot and label takes its
## look from here, so the whole HUD stays one style.
##
## A UI theme module may dress any role with art through the generic UI slot "game.style":
## `build_ui("game.style", {"role": <role>})` returns a StyleBox, or null to keep the plain look
## below. Roles: panel, button, button_hover, button_pressed, button_disabled, button_small,
## button_small_hover, button_small_pressed, slot. Without a theme (or with it switched off) the
## plain look is used, so nothing depends on the theme. A theme may also supply the title screen's
## logo through the "game.logo" UI slot (a Texture2D); without one the title is lettered. The
## screens before the game show a still picture, never the live world: the "game.backdrop" slot
## ({"screen": "title" or "menu"}) gives a Texture2D, else a dark painted fallback is drawn.
##
## The screens before the game (title, sign-in, world and character choice) are dressed the same
## way by `dress()`, which styles a built screen by node type; a node may ask for a variant with
## the meta "style": "danger" (red text), "card" (a selectable card), "link" (plain text that
## lights up) or "keep" (left alone). Menu buttons stacked in a column keep one plate width.

const IronFrame := preload("res://scripts/screens/iron_frame.gd")
const TITLE := Color("#e6c27a")
const TEXT := Color("#e9dcc4")
const MUTED := Color("#9d9384")
const ACCENT := Color("#d6913f")
const DANGER := Color("#e0574c")
const GOOD := Color("#8fd16a")
const SHADOW := Color("#08090b")
const IRON := Color("#121417")
const IRON_LIT := Color("#24272c")
const EDGE := Color("#6b6256")
const EDGE_LIT := Color("#c9a25d")

var _manager


func _init(manager = null) -> void:
	_manager = manager


## The look for `role`: the theme's art when a theme supplies it, else the plain look.
func box(role: String) -> StyleBox:
	if _manager != null:
		var art: Variant = _manager.build_ui("game.style", {"role": role})
		if art is StyleBox:
			return art
	return plain(role)


static func plain(role: String) -> StyleBox:
	match role:
		"window":
			return IronFrame.new()
		"panel":
			return flat(Color(IRON, 0.94), EDGE, 2, 3, 18, true)
		"button", "button_small":
			return flat(IRON_LIT, EDGE, 2, 3, 6)
		"button_hover", "button_small_hover":
			return flat(Color("#30333a"), EDGE_LIT, 2, 3, 6)
		"button_pressed", "button_small_pressed":
			return flat(Color("#17181c"), EDGE_LIT, 3, 3, 6)
		"button_disabled":
			return flat(Color("#1a1b1e"), Color("#3c3934"), 2, 3, 6)
		"slot":
			return flat(Color(Color("#0b0c0e"), 0.92), Color("#4a453e"), 2, 2, 2)
	return flat(IRON, EDGE, 2, 3, 6)


static func flat(fill: Color, edge: Color, width: int, radius: int, margin: int, shadow := false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	if shadow:
		style.shadow_color = Color(0, 0, 0, 0.6)
		style.shadow_size = 10
	return style


## Dresses a PanelContainer (or Panel) as a plain iron bar (hotbar, pads). `margin` < 0 keeps
## the role's own.
func panel(node: Control, margin := -1) -> void:
	var style := box("panel").duplicate() as StyleBox
	if margin >= 0:
		style.set_content_margin_all(margin)
	node.add_theme_stylebox_override("panel", style)


## Dresses a PanelContainer as a window: the framed border every window shares (iron edge, gold
## trim, corner brackets), or the "panel_frame" art when hud-frames has it. `margin` < 0 keeps
## the frame's own.
func window(node: Control, margin := -1) -> void:
	node.add_theme_stylebox_override("panel", window_style(margin))


## The window frame as a StyleBox, for code that sets styles itself.
func window_style(margin := -1) -> StyleBox:
	var style := box("window").duplicate() as StyleBox
	if margin >= 0:
		style.set_content_margin_all(maxi(margin, 12))
	return style


## Dresses a Button. `small` is for square icon buttons (close, tabs, +), which stay plain-edged
## so ornate art is not squeezed.
func button(node: Button, small := false) -> void:
	var prefix := "button_small" if small else "button"
	node.add_theme_stylebox_override("normal", box(prefix))
	node.add_theme_stylebox_override("hover", box(prefix + "_hover"))
	node.add_theme_stylebox_override("pressed", box(prefix + "_pressed"))
	node.add_theme_stylebox_override("hover_pressed", box(prefix + "_pressed"))
	node.add_theme_stylebox_override("disabled", box("button_disabled"))
	node.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	node.add_theme_color_override("font_color", TEXT)
	node.add_theme_color_override("font_hover_color", TITLE)
	node.add_theme_color_override("font_pressed_color", TITLE)
	node.add_theme_color_override("font_hover_pressed_color", TITLE)
	node.add_theme_color_override("font_disabled_color", MUTED)
	node.add_theme_color_override("font_outline_color", SHADOW)
	node.add_theme_constant_override("outline_size", 3)


## A tab on a rail: lit when it is the open one.
func tab(node: Button, open: bool) -> void:
	button(node, true)
	if open:
		node.add_theme_stylebox_override("normal", box("button_small_pressed"))
		node.add_theme_color_override("font_color", TITLE)


## An item cell. `edge` is the rarity colour for a filled cell; empty cells keep the plain edge.
func slot(edge := Color(0, 0, 0, 0), filled := false) -> StyleBox:
	var style := box("slot").duplicate() as StyleBox
	if filled and style is StyleBoxFlat:
		style.border_color = edge
		style.set_border_width_all(3)
	return style


## Colours a Label: "title", "text", "muted", "accent", "danger" or "good", with a dark outline so
## it reads over the world.
func label(node: Label, kind := "text", outline := 3) -> void:
	var colors := {"title": TITLE, "text": TEXT, "muted": MUTED, "accent": ACCENT, "danger": DANGER, "good": GOOD}
	node.add_theme_color_override("font_color", colors.get(kind, TEXT))
	node.add_theme_color_override("font_outline_color", SHADOW)
	node.add_theme_constant_override("outline_size", outline)


## A text field: dark well with a bronze underline that lights up while typing.
func field(node: LineEdit) -> void:
	field_box(node)


## Dresses any text box (LineEdit or TextEdit) as a dark well with a lit edge when focused.
func field_box(node: Control) -> void:
	var well := flat(Color(Color("#0b0c0e"), 0.9), Color("#2c2d31"), 1, 2, 10)
	well.border_width_bottom = 2
	well.border_color = EDGE
	var lit := well.duplicate()
	lit.border_color = EDGE_LIT
	node.add_theme_stylebox_override("normal", well)
	node.add_theme_stylebox_override("focus", lit)
	node.add_theme_stylebox_override("read_only", well)
	node.add_theme_color_override("font_color", TEXT)
	node.add_theme_color_override("font_placeholder_color", MUTED)
	node.add_theme_color_override("caret_color", TITLE)
	node.add_theme_color_override("selection_color", Color(EDGE_LIT, 0.35))


## Lettering for big titles: the UI font, bolder and spaced out.
func title_font(spacing := 8) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.spacing_glyph = spacing
	font.variation_embolden = 0.7
	return font


## The theme's title logo, or null to letter the title instead.
func logo() -> Texture2D:
	if _manager != null:
		var art: Variant = _manager.build_ui("game.logo", {})
		if art is Texture2D:
			return art
	return null


## The still picture behind the screens before the game: the theme's art for `screen` ("title"
## or "menu"), or null.
func scene_art(screen: String) -> Texture2D:
	if _manager != null:
		var art: Variant = _manager.build_ui("game.backdrop", {"screen": screen})
		if art is Texture2D:
			return art
	return null


## Fills the screen behind a menu with a still picture (`art`, covering the screen, or a dark
## painted fallback), then darkens its edges, and the left side more when `left` is set so a
## title there reads.
static func backdrop(parent: Node, left := false, art: Texture2D = null) -> void:
	var scene := TextureRect.new()
	scene.name = "Scene"
	scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scene.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if art != null:
		scene.texture = art
	else:
		# Dark iron at the top fading to near black, with a low ember glow from below.
		var sky := Gradient.new()
		sky.set_color(0, Color("#1d2026"))
		sky.set_color(1, Color("#08090b"))
		var sky_texture := GradientTexture2D.new()
		sky_texture.gradient = sky
		sky_texture.fill_from = Vector2(0.5, 0.0)
		sky_texture.fill_to = Vector2(0.5, 1.0)
		scene.texture = sky_texture
		var ember := Gradient.new()
		ember.set_color(0, Color(0.55, 0.3, 0.12, 0.35))
		ember.set_color(1, Color(0.55, 0.3, 0.12, 0.0))
		var ember_texture := GradientTexture2D.new()
		ember_texture.gradient = ember
		ember_texture.fill = GradientTexture2D.FILL_RADIAL
		ember_texture.fill_from = Vector2(0.55, 1.05)
		ember_texture.fill_to = Vector2(1.15, 0.2)
		var glow := TextureRect.new()
		glow.name = "Glow"
		glow.texture = ember_texture
		glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		scene.add_child(glow)
	parent.add_child(scene)
	parent.move_child(scene, 0)
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0, 0, 0, 0.15))
	gradient.set_color(1, Color(0, 0, 0, 0.8))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.45)
	texture.fill_to = Vector2(1.1, 1.1)
	var shade := TextureRect.new()
	shade.name = "Backdrop"
	shade.texture = texture
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(shade)
	parent.move_child(shade, 1)
	if left:
		var side := Gradient.new()
		side.set_color(0, Color(0, 0, 0, 0.75))
		side.set_color(1, Color(0, 0, 0, 0))
		var side_texture := GradientTexture2D.new()
		side_texture.gradient = side
		side_texture.fill_to = Vector2(0.6, 0.0)
		var band := TextureRect.new()
		band.name = "TitleShade"
		band.texture = side_texture
		band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(band)
		parent.move_child(band, 2)


## Styles a built screen by node type: windows, buttons, fields, check boxes and text.
func dress(root: Node) -> void:
	for node in root.find_children("*", "", true, false):
		var variant := str(node.get_meta("style", ""))
		if variant == "keep":
			continue
		if node is CheckBox or node is CheckButton:
			node.add_theme_color_override("font_color", TEXT)
			node.add_theme_color_override("font_hover_color", TITLE)
			node.add_theme_color_override("font_pressed_color", TEXT)
		elif node is OptionButton:
			button(node, true)
			node.add_theme_color_override("font_color", TEXT)
		elif node is Button:
			# Tall or multi-line buttons are cards (portraits, game tiles), and icon-only or
			# one-glyph buttons stay plain-edged: the plate art only suits a line of text.
			if variant == "" and (node.custom_minimum_size.y >= 80.0 or node.text.contains("\n")):
				variant = "card"
			if variant == "" and node.text.strip_edges().length() <= 2:
				button(node, true)
				continue
			if variant == "card":
				var card := slot(EDGE, true)
				card.set_content_margin_all(12)
				var lit := slot(EDGE_LIT, true)
				lit.set_content_margin_all(12)
				node.add_theme_stylebox_override("normal", card)
				node.add_theme_stylebox_override("hover", lit)
				node.add_theme_stylebox_override("pressed", lit)
				node.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
				node.add_theme_color_override("font_color", TEXT)
				node.add_theme_color_override("font_hover_color", TITLE)
				continue
			if variant == "link":
				for state in ["normal", "hover", "pressed", "focus"]:
					node.add_theme_stylebox_override(state, StyleBoxEmpty.new())
				node.add_theme_color_override("font_color", ACCENT)
				node.add_theme_color_override("font_hover_color", TITLE)
				node.add_theme_color_override("font_pressed_color", TITLE)
				continue
			button(node)
			# Stacked menu buttons: one plate size, centred, tall enough for the plate's ends.
			if node.get_parent() is VBoxContainer and not node.toggle_mode:
				node.custom_minimum_size = Vector2(maxf(node.custom_minimum_size.x, 320.0), maxf(node.custom_minimum_size.y, 54.0))
				if node.size_flags_horizontal == Control.SIZE_FILL:
					node.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			# Plates in a row get enough room for the ornate ends.
			elif node.get_parent() is HBoxContainer:
				node.custom_minimum_size = Vector2(maxf(node.custom_minimum_size.x, 150.0), maxf(node.custom_minimum_size.y, 46.0))
			if node.toggle_mode:
				var chosen := flat(Color("#3a2f1c"), TITLE, 3, 3, 6)
				node.add_theme_stylebox_override("pressed", chosen)
				node.add_theme_stylebox_override("hover_pressed", chosen)
			if variant == "danger":
				node.add_theme_color_override("font_color", DANGER)
				node.add_theme_color_override("font_hover_color", DANGER)
		elif node is LineEdit:
			field(node)
		elif node is TextEdit:
			field_box(node)
		elif node is PanelContainer:
			if node.get_parent() is CenterContainer or node.get_parent() == root:
				window(node, 26)
			else:
				node.add_theme_stylebox_override("panel", slot(EDGE, true))
		elif node is Label:
			_dress_label(node)


func _dress_label(node: Label) -> void:
	var size := node.get_theme_font_size("font_size")
	var current := node.get_theme_color("font_color")
	if size >= 22:
		label(node, "title", 4)
		node.add_theme_font_override("font", title_font(3))
	elif current.r > 0.9 and current.g > 0.7 and current.b < 0.62:
		label(node, "accent")
	elif size <= 13 or (current.g > current.r + 0.2 and current.b > current.r + 0.2):
		label(node, "muted", 2)
	else:
		label(node, "text")
