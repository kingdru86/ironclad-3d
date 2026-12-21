extends RefCounted
## The in-game UI look, in the gothic iron style of the HUD: dark iron panels with worn bronze
## edges, bone-white text and gold titles. Every in-game panel, button, slot and label takes its
## look from here, so the whole HUD stays one style.
##
## A UI theme module may dress any role with art through the generic UI slot "game.style":
## `build_ui("game.style", {"role": <role>})` returns a StyleBox, or null to keep the plain look
## below. Roles: panel, button, button_hover, button_pressed, button_disabled, button_small,
## button_small_hover, button_small_pressed, slot. Without a theme (or with it switched off) the
## plain look is used, so nothing depends on the theme.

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


static func plain(role: String) -> StyleBoxFlat:
	match role:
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


## Dresses a PanelContainer (or Panel) as an in-game window. `margin` < 0 keeps the role's own.
func panel(node: Control, margin := -1) -> void:
	var style := box("panel").duplicate() as StyleBox
	if margin >= 0:
		style.set_content_margin_all(margin)
	node.add_theme_stylebox_override("panel", style)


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
