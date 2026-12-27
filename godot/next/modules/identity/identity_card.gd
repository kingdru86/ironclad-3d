extends VBoxContainer
## The identity card at the top of the community's left panel: the player's banner (their cover
## picture), a framed portrait, name and User ID (both open the profile), the title they wear,
## their badges, presence and what they are playing, their guild with its crest and rank, their
## character, and SHOWCASE. Draws only what the server's view holds.

const Crest := preload("res://modules/identity/crest.gd")

var provider
var context: Dictionary
var _body: VBoxContainer


func _ready() -> void:
	name = "IdentityCard"
	add_theme_constant_override("separation", 4)
	var top := Control.new()
	top.name = "BannerArea"
	top.custom_minimum_size = Vector2(0, 118)
	top.clip_contents = true
	add_child(top)
	var banner_context: Dictionary = context.duplicate()
	banner_context["media_username"] = provider.viewer
	var banner: Variant = context.get("ui_factory").call("profile.banner", banner_context) if context.get("ui_factory") is Callable else null
	var base := ColorRect.new()
	base.color = Color("#1b1712")
	base.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	base.custom_minimum_size.y = 74
	base.size.y = 74
	top.add_child(base)
	if banner is Control:
		banner.name = "Banner"
		banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		banner.offset_bottom = 74
		top.add_child(banner)
	var frame := PanelContainer.new()
	frame.name = "PortraitFrame"
	frame.position = Vector2(8, 26)
	frame.custom_minimum_size = Vector2(78, 90)
	var style = context.get("style")
	if style != null:
		frame.add_theme_stylebox_override("panel", style.window_style(5))
	top.add_child(frame)
	var portrait: Variant = context.get("ui_factory").call("profile.avatar", context) if context.get("ui_factory") is Callable else null
	if portrait is Control:
		portrait.custom_minimum_size = Vector2(66, 78)
		frame.add_child(portrait)
	else:
		var letter := _label(str(context.get("account", {}).get("username", "?")).left(1).to_upper(), 34, "title")
		letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		frame.add_child(letter)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 3)
	add_child(_body)
	provider.changed.connect(_fill)
	_fill()


func _exit_tree() -> void:
	if provider != null and provider.changed.is_connected(_fill):
		provider.changed.disconnect(_fill)


func _fill() -> void:
	if not is_instance_valid(_body):
		return
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var account: Dictionary = context.get("account", {})
	var view: Dictionary = provider.view_of(provider.viewer)
	var name_button := _link(str(account.get("display_name", "")) if not str(account.get("display_name", "")).is_empty() else str(account.get("username", "Survivor")), 19, "PROFILE")
	name_button.name = "IdentityName"
	_body.add_child(name_button)
	if not str(view.get("title", "")).is_empty():
		var title := _label(str(view["title"]), 13, "accent")
		title.name = "IdentityTitle"
		_body.add_child(title)
	var id_button := _link("ID  " + str(account.get("user_id", "")), 12, "PROFILE")
	id_button.name = "IdentityId"
	_body.add_child(id_button)
	var badges: Array = view.get("badges", []) if view.get("badges") is Array else []
	if not badges.is_empty():
		var row := HFlowContainer.new()
		row.name = "Badges"
		row.add_theme_constant_override("h_separation", 3)
		row.add_theme_constant_override("v_separation", 3)
		for badge: Variant in badges:
			if badge is Dictionary:
				row.add_child(_badge(badge))
		_body.add_child(row)
	var playing: Variant = view.get("playing")
	# The player picks their own status when the presence module offers a picker.
	var picker: Variant = context.get("ui_factory").call("social.presence_picker", context) if context.get("ui_factory") is Callable else null
	if picker is Control:
		_body.add_child(picker)
	else:
		var presence := _label("● In game" if playing is Dictionary else "● Online", 13, "good")
		presence.name = "IdentityPresence"
		_body.add_child(presence)
	if playing is Dictionary:
		var now := _label("Playing %s as %s" % [str(playing.get("game", "")), str(playing.get("character", ""))], 12, "muted")
		now.name = "IdentityPlaying"
		_body.add_child(now)
	var guild: Variant = view.get("guild")
	if guild is Dictionary:
		var row := HBoxContainer.new()
		row.name = "IdentityGuild"
		row.add_theme_constant_override("separation", 6)
		var crest := Crest.new()
		crest.guild_name = str(guild.get("name", ""))
		crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(crest)
		var text := _label("%s\n%s" % [str(guild.get("name", "")), str(guild.get("rank", "")).capitalize()], 12, "text")
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		_body.add_child(row)
	var character := str(provider.character_line(view))
	if not character.is_empty():
		var who := _label("%s\n%s" % [str(view["character"].get("name", "")), character], 12, "text")
		who.name = "IdentityCharacter"
		_body.add_child(who)
		var show := Button.new()
		show.name = "OpenShowcase"
		show.text = "SHOWCASE"
		show.custom_minimum_size.y = 34
		show.focus_mode = Control.FOCUS_NONE
		if context.get("style") != null:
			context["style"].button(show, true)
		show.pressed.connect(func(): provider.open_showcase(provider.viewer, context.get("style")))
		_body.add_child(show)


## A small framed badge: its first letters, with the full name on hover.
func _badge(badge: Dictionary) -> Control:
	var tile := PanelContainer.new()
	tile.name = "Badge_" + str(badge.get("id", ""))
	tile.tooltip_text = str(badge.get("name", "")) + ("\nTitle: " + str(badge["title"]) if not str(badge.get("title", "")).is_empty() else "")
	tile.custom_minimum_size = Vector2(26, 26)
	var style = context.get("style")
	if style != null:
		tile.add_theme_stylebox_override("panel", style.slot(style.ACCENT, true))
	var glyph := _label("★", 12, "accent")
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(glyph)
	return tile


func _link(text: String, font_size: int, route: String) -> Button:
	var button := Button.new()
	button.text = text
	button.flat = true
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", font_size)
	var style = context.get("style")
	if style != null:
		button.add_theme_color_override("font_color", style.TITLE if font_size >= 16 else style.MUTED)
		button.add_theme_color_override("font_hover_color", style.ACCENT)
	var navigation: Dictionary = context.get("navigation", {})
	if navigation.has(route):
		button.pressed.connect(navigation[route])
	return button


func _label(text: String, font_size: int, kind: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	var style = context.get("style")
	if style != null:
		style.label(label, kind, 2)
	return label
