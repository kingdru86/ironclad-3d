extends VBoxContainer
## The identity section of a profile page. On your own profile: the title you wear (from the
## badges you have earned), who may see each part of your identity, and SHOWCASE. On another
## player's: their title, badges, guild, character, what they are playing and SHOWCASE — only
## what their privacy lets you see.

const Crest := preload("res://modules/identity/crest.gd")
const VISIBILITY_NAMES := {"public": "Everyone", "friends": "Friends only", "private": "Only me"}

var provider
var context: Dictionary
var username := ""


func _ready() -> void:
	name = "IdentitySection"
	add_theme_constant_override("separation", 8)
	provider.changed.connect(_fill)
	_fill()


func _exit_tree() -> void:
	if provider != null and provider.changed.is_connected(_fill):
		provider.changed.disconnect(_fill)


func _own() -> bool:
	return username.is_empty() or username == provider.viewer


func _fill() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var view: Dictionary = provider.view_of(username)
	add_child(_label("IDENTITY", 18, "title"))
	if view.is_empty():
		add_child(_label(provider.message if not provider.message.is_empty() else "Loading…", 13, "muted"))
		return
	if not str(view.get("title", "")).is_empty():
		add_child(_label(str(view["title"]), 15, "accent"))
	var badges: Array = view.get("badges", []) if view.get("badges") is Array else []
	if not badges.is_empty():
		add_child(_label("Badges: " + ", ".join(badges.filter(func(b): return b is Dictionary).map(func(b): return str(b.get("name", "")))), 13, "text"))
	elif view.has("badges"):
		add_child(_label("No badges yet. They are earned in the game: levels, rebirths, guilds.", 12, "muted"))
	if view.get("playing") is Dictionary:
		add_child(_label("Playing %s as %s" % [str(view["playing"].get("game", "")), str(view["playing"].get("character", ""))], 13, "good"))
	if view.get("guild") is Dictionary:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var crest := Crest.new()
		crest.guild_name = str(view["guild"].get("name", ""))
		crest.custom_minimum_size = Vector2(30, 34)
		crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(crest)
		var guild_line := _label("%s  •  %s" % [str(view["guild"].get("name", "")), str(view["guild"].get("rank", "")).capitalize()], 14, "text")
		guild_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(guild_line)
		add_child(row)
	var line := str(provider.character_line(view))
	if not line.is_empty():
		add_child(_label("%s  —  %s" % [str(view["character"].get("name", "")), line], 14, "text"))
		var show := _button("SHOWCASE", func(): provider.open_showcase(username if not _own() else provider.viewer, context.get("style")))
		show.name = "ProfileShowcase"
		add_child(show)
	if _own():
		_own_controls(view)


## Title picker and privacy choices, on your own profile only.
func _own_controls(view: Dictionary) -> void:
	var titles: Array = (view.get("badges", []) if view.get("badges") is Array else []).filter(func(b): return b is Dictionary and not str(b.get("title", "")).is_empty())
	var picker := OptionButton.new()
	picker.name = "TitlePicker"
	picker.add_item("No title")
	picker.set_item_metadata(0, "")
	for badge: Dictionary in titles:
		picker.add_item(str(badge["title"]))
		picker.set_item_metadata(picker.item_count - 1, str(badge["id"]))
		if str(badge["title"]) == str(view.get("title", "")):
			picker.selected = picker.item_count - 1
	picker.disabled = titles.is_empty()
	picker.item_selected.connect(func(index): provider.wear_title(str(picker.get_item_metadata(index))))
	add_child(_pair("Title", picker))
	var privacy: Dictionary = view.get("privacy", {}) if view.get("privacy") is Dictionary else {}
	add_child(_label("Who can see your identity", 14, "title"))
	for part: Array in provider.PRIVACY_PARTS:
		var choice := OptionButton.new()
		choice.name = "Privacy_" + part[0]
		for visibility: String in provider.VISIBILITIES:
			choice.add_item(VISIBILITY_NAMES[visibility])
		choice.selected = provider.VISIBILITIES.find(str(privacy.get(part[0], "public")))
		var key: String = part[0]
		choice.item_selected.connect(func(index): provider.save_privacy(key, provider.VISIBILITIES[index]))
		add_child(_pair(part[1], choice))


func _pair(caption: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label := _label(caption, 13, "text")
	label.custom_minimum_size.x = 120
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if context.get("style") != null and control is Button:
		context["style"].button(control, true)
	row.add_child(control)
	return row


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(200, 46)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if context.get("style") != null:
		context["style"].button(button)
	button.pressed.connect(action)
	return button


func _label(text: String, font_size: int, kind: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	if context.get("style") != null:
		context["style"].label(label, kind, 2)
	return label
