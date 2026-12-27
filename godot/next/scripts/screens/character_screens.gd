extends "res://scripts/screens/screen_base.gd"
## Character select and creation, the same for Single Player and Multiplayer. An account keeps up
## to MAX_CHARACTERS (the server enforces it). Picking a character plays it at once; with none yet
## the create form opens straight away, and a newly created character is played at once too.
## Deleting asks for the character's name typed out first, since it cannot be undone.
## Each character is made for one game version (Eternal, Seasonal or Blitz); Seasonal and Blitz
## characters move to Eternal when their round ends.

const CLASSES := ["Warrior", "Trojan", "Archer", "Sorcerer", "Paladin", "Cleric"]
const MAX_CHARACTERS := 5
const NAME_LIMIT := 24
## The game versions a character can be made for: name, one-line description. The server keeps
## the same list and refuses anything else.
## The numbers are the server's defaults (versions-seasonal and versions-blitz settings).
const WORLDS := [["Eternal", "Permanent progression that never resets."],
	["Seasonal", "90-day seasons; the island gets new layouts each season."],
	["Blitz", "45-day rounds (half a season) with 4x experience and 4x gear drops."]]
## What happens when a Seasonal or Blitz round ends.
const ROUND_END_NOTE := "When it ends, the character moves to Eternal with everything it earned."
const PATH := "/v1/characters"
const DELETE_PATH := "/v1/characters/delete"

## The account's characters as the server last listed them.
var roster: Array = []
## "list", "create" or "delete" while a reply from the server is due, else "".
var waiting := ""
var picked_class := "Warrior"
var picked_world := "Eternal"
## What was picked for how the character looks (body, skin, hair), filled in by the module that offers it.
var picked_look: Dictionary = {}
var world_note: Label
var name_field: LineEdit
var message: Label
var create_button: Button
var confirm_field: LineEdit
var delete_button: Button


## Lists the account's characters, then shows them (or the create form when there are none).
func show_select() -> void:
	_open("CHOOSE YOUR CHARACTER", "Single Player" if app.solo_mode() else "Multiplayer")
	message = add_message_label()
	message.text = "Loading your characters…"
	_ask("list", {}, HTTPClient.METHOD_GET)
	_add_back()


## The create form: a name and one of the classes.
func show_create() -> void:
	_open("CREATE YOUR CHARACTER", "%d of %d character slots used" % [roster.size(), MAX_CHARACTERS])
	# How the character looks has nothing to do with its class; an optional module offers the choices.
	picked_look = {}
	var look_picker: Variant = app.module_manager.build_ui("character.look", {"picked": picked_look})
	var beside: bool = look_picker is Control
	if beside:
		_open_columns(look_picker)
	name_field = add_field("Character name")
	name_field.max_length = NAME_LIMIT
	var grid := GridContainer.new()
	grid.columns = 2 if beside else 3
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
		button.pressed.connect(func(): picked_class = class_id)
		grid.add_child(button)
	add_title("GAME VERSION", 16, appearance.color_for("#ffe2a0"))
	var versions := HBoxContainer.new()
	versions.add_theme_constant_override("separation", 10)
	versions.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(versions)
	var version_group := ButtonGroup.new()
	for world: Array in WORLDS:
		var version := Button.new()
		version.name = "World_" + world[0]
		version.text = world[0]
		version.toggle_mode = true
		version.button_group = version_group
		version.button_pressed = world[0] == picked_world
		version.custom_minimum_size = Vector2(125 if beside else 190, 48)
		version.pressed.connect(func(): picked_world = world[0]; _show_world_note())
		versions.add_child(version)
	world_note = add_message_label()
	_show_world_note()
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
	_ask("create", {"name": name, "class": picked_class, "world": picked_world, "payload": {"level": 1, "look": picked_look}}, HTTPClient.METHOD_POST)


## What the picked version is and, for Seasonal and Blitz, what happens when its round ends.
func _show_world_note() -> void:
	var description := ""
	for world: Array in WORLDS:
		if world[0] == picked_world:
			description = world[1]
	world_note.text = description
	if picked_world != "Eternal":
		world_note.text += "\n" + ROUND_END_NOTE


## Asks to delete `character`: its name must be typed to confirm.
func show_delete(character: Dictionary) -> void:
	var name := str(character.get("name", ""))
	_open("DELETE %s?" % name.to_upper(), "%s  •  %s. This cannot be undone." % [name, str(character.get("class", ""))])
	add_title("Type the character's name to confirm.", 14, appearance.color_for("#c6d5dc"))
	confirm_field = add_field(name)
	message = add_message_label()
	delete_button = Button.new()
	delete_button.text = "DELETE FOREVER"
	delete_button.custom_minimum_size = Vector2(0, 52)
	delete_button.disabled = true
	delete_button.set_meta("style", "danger")
	confirm_field.text_changed.connect(func(text): delete_button.disabled = text.strip_edges() != name)
	delete_button.pressed.connect(func():
		delete_button.disabled = true
		message.text = "Deleting %s…" % name
		_ask("delete", {"name": name}, HTTPClient.METHOD_POST, DELETE_PATH))
	content.add_child(delete_button)
	add_button("CANCEL", show_select)


## Plays `character` now.
func play(character: Dictionary) -> void:
	var name := str(character.get("name", ""))
	var payload: Dictionary = character.get("payload", {}) if character.get("payload") is Dictionary else {}
	app.selected_character = name
	selected_class = str(character.get("class", "Warrior"))
	selected_server = world_of(character)
	app.characters.select_character({"name": name, "class": selected_class,
		"level": int(payload.get("level", 1)), "world": selected_server})
	app.event_bus.publish("character.play", {"name": name, "look": payload.get("look", {})})
	# Single Player has one hidden account for every character, so its profile shows the one
	# being played instead of the account's internal name.
	if app.solo_mode():
		app.auth.account["display_name"] = name
		app.social.profile["display_name"] = name
		app.remote_auth.update_profile({"display_name": name})
	app.show_game()


func _on_reply(result: Dictionary) -> void:
	if not str(result.get("path", "")) in [PATH, DELETE_PATH] or waiting.is_empty():
		return
	var was := waiting
	waiting = ""
	if screen != ScreenIds.Screen.CHARACTER:
		return
	if not result.get("ok", false):
		message.text = str(result.get("message", "Could not reach your characters."))
		if was == "create":
			create_button.disabled = false
		elif was == "delete":
			delete_button.disabled = false
		return
	roster = (result.get("characters", []) as Array).filter(func(c): return c is Dictionary)
	if was == "create" and not roster.is_empty():
		play(roster[-1])
	elif roster.is_empty():
		show_create()
	elif was == "delete":
		show_select()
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
		button.text = "%s\n%s  •  Level %d  •  %s" % [str(character.get("name", "")), str(character.get("class", "")),
			int(payload.get("level", 1)), world_of(character)]
		button.custom_minimum_size = Vector2(0, 64)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(play.bind(character))
		button.set_meta("style", "card")
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var remove := Button.new()
		remove.name = "Delete_" + str(character.get("name", ""))
		remove.text = "DELETE"
		remove.custom_minimum_size = Vector2(110, 64)
		remove.set_meta("style", "danger")
		remove.pressed.connect(show_delete.bind(character))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(button)
		row.add_child(remove)
		content.add_child(row)
		content.move_child(row, at)
		at += 1
	if roster.size() < MAX_CHARACTERS:
		var add := Button.new()
		add.text = "+  NEW CHARACTER"
		add.custom_minimum_size = Vector2(0, 52)
		add.pressed.connect(show_create)
		content.add_child(add)
		content.move_child(add, at)
	app.dress_pregame()


## The game version `character` was made for; characters from before versions are Eternal.
static func world_of(character: Dictionary) -> String:
	var world := str(character.get("world", ""))
	return world if not world.is_empty() else "Eternal"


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


## Puts the look picker on the left and everything added after it on the right, so the form fits a phone.
func _open_columns(left: Control) -> void:
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	content.add_child(columns)
	left.custom_minimum_size.x = 500
	columns.add_child(left)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 400
	right.add_theme_constant_override("separation", 10)
	columns.add_child(right)
	content = right


func _ask(kind: String, body: Dictionary, method: int, path := PATH) -> void:
	if not app.remote_auth.completed.is_connected(_on_reply):
		app.remote_auth.completed.connect(_on_reply)
	waiting = kind
	app.remote_auth.request_json(path, body, true, method)


func _add_back() -> void:
	if app.solo_mode():
		add_button("BACK TO MENU", app.show_title)
	else:
		add_button("SIGN OUT", app.sign_out)
