extends "res://scripts/module_page.gd"
## A player's Character Showcase. Viewing someone else shows their chosen character, tagline
## and highlights. Viewing yourself adds the editor: choose a character, a display mode, a
## tagline, up to five highlights (one per line) and who may see it.
## The server decides who may see a showcase; a hidden one simply is not shown.

const VISIBILITY_NAMES := ["public", "friends", "private"]

var _target := ""
var _card: VBoxContainer
var _character: OptionButton
var _mode: OptionButton
var _tagline: LineEdit
var _highlights: TextEdit
var _visibility: OptionButton


## Chooses whose showcase to show ("" means the viewer's own) and asks the server for it.
func show_for(user: String) -> void:
	_target = user
	_card = VBoxContainer.new()
	add_child(_card)
	ask("/v1/showcase/view" + ("?user_id=" + user.uri_encode() if user != "" else ""), {}, HTTPClient.METHOD_GET)


## Draws a view reply. A refusal (nothing to show or not allowed) draws nothing for other players.
func handle_reply(result: Dictionary) -> void:
	if not result.get("ok", false):
		if _target == "" or str(result.get("path", "")) == "/v1/showcase/save":
			say(str(result.get("message", result.get("error", "That did not work."))))
		return
	if str(result.get("path", "")) == "/v1/showcase/save":
		say("Showcase saved.")
		ask("/v1/showcase/view", {}, HTTPClient.METHOD_GET)
		return
	var showcase: Dictionary = result["showcase"] if typeof(result.get("showcase")) == TYPE_DICTIONARY else {}
	clear(_card)
	if not showcase.is_empty():
		_card.add_child(_show(showcase))
	if _target == "":
		_edit(showcase, result)


## The card other players see: heading, character, tagline and highlights.
func _show(showcase: Dictionary) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.add_child(section("CHARACTER SHOWCASE"))
	var character: Dictionary = showcase["character"] if typeof(showcase.get("character")) == TYPE_DICTIONARY else {}
	box.add_child(label("%s  the %s" % [str(character.get("name", "")), str(character.get("class", ""))], 18, "highlight"))
	if str(showcase.get("tagline", "")) != "":
		box.add_child(label(str(showcase.get("tagline", "")), 13))
	for highlight in showcase.get("highlights", []) if typeof(showcase.get("highlights")) == TYPE_ARRAY else []:
		box.add_child(label("• " + str(highlight), 12, "muted"))
	return box


## The editor for your own showcase, filled with what is saved.
func _edit(showcase: Dictionary, result: Dictionary) -> void:
	var characters: Array = result["characters"] if typeof(result.get("characters")) == TYPE_ARRAY else []
	var modes: Array = result["modes"] if typeof(result.get("modes")) == TYPE_ARRAY else []
	if characters.is_empty():
		_card.add_child(label("Create a character to show it on your profile.", 12, "muted"))
		return
	_card.add_child(section("EDIT YOUR SHOWCASE"))
	_character = OptionButton.new()
	for character in characters:
		_character.add_item(str(character.get("name", "")) + "  (" + str(character.get("class", "")) + ")")
		_character.set_item_metadata(_character.item_count - 1, str(character.get("name", "")))
		if showcase.has("character") and str(showcase["character"].get("name", "")) == str(character.get("name", "")):
			_character.select(_character.item_count - 1)
	_card.add_child(_character)
	_mode = OptionButton.new()
	for mode in modes:
		_mode.add_item(str(mode))
		if str(showcase.get("mode", "")) == str(mode):
			_mode.select(_mode.item_count - 1)
	if modes.size() > 1:
		_card.add_child(_mode)
	_tagline = field("Tagline (up to 80 characters)", str(showcase.get("tagline", "")))
	_card.add_child(_tagline)
	_highlights = TextEdit.new()
	_highlights.placeholder_text = "Highlights, one per line (up to 5)"
	_highlights.custom_minimum_size.y = 80
	_highlights.text = "\n".join(showcase.get("highlights", []) if typeof(showcase.get("highlights")) == TYPE_ARRAY else [])
	_card.add_child(_highlights)
	_visibility = OptionButton.new()
	for name in VISIBILITY_NAMES:
		_visibility.add_item("Visible to: " + name)
		if str(showcase.get("visibility", "public")) == name:
			_visibility.select(_visibility.item_count - 1)
	_card.add_child(_visibility)
	_card.add_child(button("SAVE SHOWCASE", _save))


## Sends the editor's fields. The server checks every one of them.
func _save() -> void:
	var lines: Array = []
	for line in _highlights.text.split("\n"):
		if not line.strip_edges().is_empty():
			lines.append(line.strip_edges())
	ask("/v1/showcase/save", {
		"character": str(_character.get_item_metadata(_character.selected)),
		"mode": _mode.get_item_text(_mode.selected) if _mode.item_count > 0 else "standard",
		"tagline": _tagline.text, "highlights": lines, "visibility": VISIBILITY_NAMES[_visibility.selected],
	})
