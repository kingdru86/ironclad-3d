extends "res://scripts/screens/screen_base.gd"
## Character select and creation, the same for Single Player and Multiplayer. An account keeps up
## to MAX_CHARACTERS (the server enforces it). Picking a character plays it at once; with none yet
## the create form opens straight away, and a newly created character is played at once too.
## Deleting asks for the character's name typed out first, since it cannot be undone.
## Each character is made for one game version (Eternal, Seasonal or Blitz); Seasonal and Blitz
## characters move to Eternal when their round ends.
##
## Creating is a run of pages with BACK / NEXT, so new choices never crowd one screen. The core's
## own pages are the class and game version (first) and the name (always last). Any module can add
## a page by registering the UI slot "character.page.<order>_<id>" (pages run in <order>; the core's
## are 10 and 99), built with {"picked": the look being made, "details": Dictionary}. A page is a
## Control; its meta "page_title" names it, and an optional meta "check" Callable returning an
## error ("" when fine) stops NEXT until it is answered. What a page writes into "details" is sent
## with the new character (beside "look" and "level", which it cannot replace); the server checks
## it. A module may also register "character.preview", a Control shown beside every page.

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
const PAGE_SLOT := "character.page."
## Every page gets the same room, so the window keeps its size from page to page.
const PAGE_SIZE := Vector2(470, 330)
const DELETE_PATH := "/v1/characters/delete"

## The account's characters as the server last listed them.
var roster: Array = []
## "list", "create" or "delete" while a reply from the server is due, else "".
var waiting := ""
var picked_class := "Warrior"
var picked_world := "Eternal"
## What was picked for how the character looks (body, skin, hair), filled in by the module that offers it.
var picked_look: Dictionary = {}
## Anything else module pages picked (race, birthdate, …), sent with the new character.
var details: Dictionary = {}
## The create form's pages in order: {"title", "node": Control}, and the one showing.
var pages: Array = []
var page := 0
var page_title: Label
var dots: Label
var summary: Label
var back_button: Button
var next_button: Button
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


## The create form: the class and game version, any pages modules add, then the name.
func show_create() -> void:
	_open("CREATE YOUR CHARACTER", "%d of %d character slots used" % [roster.size(), MAX_CHARACTERS])
	picked_look = {}
	details = {}
	page_title = Label.new()
	page_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_title.add_theme_font_size_override("font_size", 17)
	page_title.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
	content.add_child(page_title)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	content.add_child(row)
	var preview: Variant = app.module_manager.build_ui("character.preview", {"picked": picked_look})
	if preview is Control:
		row.add_child(preview)
	var holder := VBoxContainer.new()
	holder.custom_minimum_size = PAGE_SIZE
	row.add_child(holder)
	pages = []
	for entry: Array in _page_list():
		entry[2].size_flags_vertical = Control.SIZE_EXPAND_FILL
		holder.add_child(entry[2])
		pages.append({"title": entry[1], "node": entry[2]})
	message = add_message_label()
	_add_steps()
	_turn(0)


## [order, title, Control] for every page, sorted: the core's two and each module's.
func _page_list() -> Array:
	var found: Array = [["10_class", "CLASS & VERSION", _class_page()]]
	var context := {"picked": picked_look, "details": details}
	for slot: String in app.module_manager.ui_slots(PAGE_SLOT):
		var node: Variant = app.module_manager.build_ui(slot, context)
		if node is Control:
			var order := slot.trim_prefix(PAGE_SLOT)
			found.append([order, str(node.get_meta("page_title", order.get_slice("_", 1).to_upper())), node])
	found.append(["99_name", "NAME", _name_page()])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return found


func _class_page() -> VBoxContainer:
	var page_box := VBoxContainer.new()
	page_box.add_theme_constant_override("separation", 10)
	var keep := content
	content = page_box
	var grid := GridContainer.new()
	grid.columns = 2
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
		version.custom_minimum_size = Vector2(125, 48)
		version.pressed.connect(func(): picked_world = world[0]; _show_world_note())
		versions.add_child(version)
	world_note = add_message_label()
	_show_world_note()
	content = keep
	return page_box


func _name_page() -> VBoxContainer:
	var page_box := VBoxContainer.new()
	page_box.add_theme_constant_override("separation", 12)
	var keep := content
	content = page_box
	name_field = add_field("Character name")
	name_field.max_length = NAME_LIMIT
	name_field.text_submitted.connect(func(_text): create())
	summary = add_message_label()
	content = keep
	return page_box


## BACK, the page dots and NEXT; on the last page CREATE AND PLAY takes NEXT's place.
func _add_steps() -> void:
	var steps := HBoxContainer.new()
	steps.alignment = BoxContainer.ALIGNMENT_CENTER
	steps.add_theme_constant_override("separation", 18)
	content.add_child(steps)
	back_button = Button.new()
	back_button.custom_minimum_size = Vector2(170, 52)
	back_button.pressed.connect(func(): _turn(page - 1) if page > 0 else _leave())
	steps.add_child(back_button)
	dots = Label.new()
	dots.add_theme_font_size_override("font_size", 18)
	dots.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
	steps.add_child(dots)
	next_button = Button.new()
	next_button.text = "NEXT"
	next_button.custom_minimum_size = Vector2(170, 52)
	next_button.pressed.connect(_next)
	steps.add_child(next_button)
	create_button = Button.new()
	create_button.text = "CREATE AND PLAY"
	create_button.custom_minimum_size = Vector2(230, 52)
	create_button.pressed.connect(create)
	steps.add_child(create_button)


## Shows page `to`, with its title, the dots and the right buttons.
func _turn(to: int) -> void:
	page = clampi(to, 0, pages.size() - 1)
	for i in pages.size():
		pages[i]["node"].visible = i == page
	var last := page == pages.size() - 1
	page_title.text = "STEP %d OF %d  ·  %s" % [page + 1, pages.size(), pages[page]["title"]]
	dots.text = " ".join(range(pages.size()).map(func(i: int) -> String: return "●" if i == page else "○"))
	back_button.text = "BACK" if page > 0 else ("CHARACTERS" if not roster.is_empty() else ("MENU" if app.solo_mode() else "SIGN OUT"))
	next_button.visible = not last
	create_button.visible = last
	message.text = ""
	summary.text = "%s  ·  %s" % [picked_class, picked_world]
	if last:
		name_field.grab_focus.call_deferred()


## On to the next page, unless this one says something still needs answering.
func _next() -> void:
	var check: Variant = pages[page]["node"].get_meta("check", null)
	if check is Callable:
		var problem := str(check.call())
		if not problem.is_empty():
			message.text = problem
			return
	_turn(page + 1)


func _leave() -> void:
	if not roster.is_empty():
		show_select()
	elif app.solo_mode():
		app.show_title()
	else:
		app.sign_out()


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
	var payload := {"level": 1, "look": picked_look}
	for key: String in details:
		if not payload.has(key):
			payload[key] = details[key]
	_ask("create", {"name": name, "class": picked_class, "world": picked_world, "payload": payload}, HTTPClient.METHOD_POST)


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
