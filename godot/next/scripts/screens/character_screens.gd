extends "res://scripts/screens/screen_base.gd"
## Character select and creation, the same for Single Player and Multiplayer. An account keeps up
## to MAX_CHARACTERS (the server enforces it). Picking a character plays it at once; with none yet
## the create form opens straight away, and a newly created character is played at once too.

const CLASSES := ["Warrior", "Trojan", "Archer", "Sorcerer", "Paladin", "Cleric"]
const MAX_CHARACTERS := 5
const NAME_LIMIT := 24
const PATH := "/v1/characters"

## The account's characters as the server last listed them.
var roster: Array = []
## "list" or "create" while a reply from the server is due, else "".
var waiting := ""
var picked_class := "Warrior"
var name_field: LineEdit
var message: Label
var create_button: Button


## Lists the account's characters, then shows them (or the create form when there are none).
func show_select() -> void:
	_open("CHOOSE YOUR CHARACTER", "%s world" % selected_server)
	message = add_message_label()
	message.text = "Loading your characters…"
	_ask("list", {}, HTTPClient.METHOD_GET)
	_add_back()


## The create form: a name and one of the classes.
func show_create() -> void:
	_open("CREATE YOUR CHARACTER", "%d of %d character slots used" % [roster.size(), MAX_CHARACTERS])
	name_field = add_field("Character name")
	name_field.max_length = NAME_LIMIT
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	content.add_child(grid)
	var group := ButtonGroup.new()
	for class_id in CLASSES:
		var button := Button.new()
		button.text = class_id
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = class_id == picked_class
		button.custom_minimum_size = Vector2(190, 48)
		button.add_theme_stylebox_override("pressed", control_style(Color("#28576b"), Color("#ffe19a"), 7, 3))
		button.pressed.connect(func(): picked_class = class_id)
		grid.add_child(button)
	message = add_message_label()
	create_button = Button.new()
	create_button.text = "CREATE AND PLAY"
	create_button.custom_minimum_size = Vector2(0, 52)
	create_button.pressed.connect(create)
	content.add_child(create_button)
	if roster.is_empty():
		_add_back()
	else:
		add_button("BACK TO CHARACTERS", show_select)


func create() -> void:
	var name := name_field.text.strip_edges()
	if name.is_empty():
		message.text = "Give your character a name."
		return
	if roster.any(func(c): return str(c.get("name", "")).to_lower() == name.to_lower()):
		message.text = "You already have a character called %s." % name
		return
	create_button.disabled = true
	message.text = "Creating %s…" % name
	_ask("create", {"name": name, "class": picked_class, "payload": {"level": 1}}, HTTPClient.METHOD_POST)


## Plays `character` now.
func play(character: Dictionary) -> void:
	var name := str(character.get("name", ""))
	var payload: Dictionary = character.get("payload", {}) if character.get("payload") is Dictionary else {}
	app.selected_character = name
	selected_class = str(character.get("class", "Warrior"))
	app.characters.select_character({"name": name, "class": selected_class,
		"level": int(payload.get("level", 1)), "world": selected_server})
	app.show_game()


func _on_reply(result: Dictionary) -> void:
	if str(result.get("path", "")) != PATH or waiting.is_empty():
		return
	var was := waiting
	waiting = ""
	if screen != ScreenIds.Screen.CHARACTER:
		return
	if not result.get("ok", false):
		message.text = str(result.get("message", "Could not reach your characters."))
		if was == "create":
			create_button.disabled = false
		return
	roster = (result.get("characters", []) as Array).filter(func(c): return c is Dictionary)
	if was == "create" and not roster.is_empty():
		play(roster[-1])
	elif roster.is_empty():
		show_create()
	else:
		_fill_slots()


## One button per character, then a create button while there is a free slot.
func _fill_slots() -> void:
	message.text = "%d of %d character slots used" % [roster.size(), MAX_CHARACTERS]
	var at := message.get_index() + 1
	for character: Dictionary in roster:
		var payload: Dictionary = character.get("payload", {}) if character.get("payload") is Dictionary else {}
		var button := Button.new()
		button.name = "Character_" + str(character.get("name", ""))
		button.text = "%s\n%s  •  Level %d" % [str(character.get("name", "")), str(character.get("class", "")), int(payload.get("level", 1))]
		button.custom_minimum_size = Vector2(0, 64)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		for look in [["normal", "#17374a", "#c99342"], ["hover", "#28576b", "#ffe19a"]]:
			var style := control_style(appearance.color_for(look[1]), appearance.color_for(look[2]), 7, 2)
			style.content_margin_left = 16
			button.add_theme_stylebox_override(look[0], style)
		button.pressed.connect(play.bind(character))
		content.add_child(button)
		content.move_child(button, at)
		at += 1
	if roster.size() < MAX_CHARACTERS:
		var add := Button.new()
		add.text = "+  NEW CHARACTER"
		add.custom_minimum_size = Vector2(0, 52)
		add.pressed.connect(show_create)
		content.add_child(add)
		content.move_child(add, at)


func _open(title: String, subtitle: String) -> void:
	screen = ScreenIds.Screen.CHARACTER
	waiting = ""
	clear_ui()
	var root := CenterContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 0)
	panel.add_theme_stylebox_override("panel", panel_style(appearance.color_for("#0d2437ee"), appearance.color_for("#d9a957")))
	root.add_child(panel)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	add_title(title, 25, appearance.color_for("#ffe2a0"))
	add_title(subtitle, 14, appearance.color_for("#c6d5dc"))


func _ask(kind: String, body: Dictionary, method: int) -> void:
	if not app.remote_auth.completed.is_connected(_on_reply):
		app.remote_auth.completed.connect(_on_reply)
	waiting = kind
	app.remote_auth.request_json(PATH, body, true, method)


func _add_back() -> void:
	if app.solo_mode():
		add_button("BACK TO MENU", app.show_title)
	else:
		add_button("BACK TO WORLDS", app.show_server)
