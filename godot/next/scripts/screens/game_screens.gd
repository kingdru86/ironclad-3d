extends "res://scripts/screens/screen_base.gd"
## Game selection, server and character choice, the in-game HUD and touch controls.

const HudLayout := preload("res://scripts/screens/hud_layout.gd")
const SheetModel := preload("res://scripts/screens/sheet_model.gd")

## The SOCIAL options beside the menu, while they are open.
var social_flyout: PanelContainer
## The menu (CHARACTER, BAG, SKILLS, SOCIAL, SYSTEM) that MENU or Esc opens, and the HUD it lives on.
var menu_panel: PanelContainer
var game_hud: Control
## The character sheet, while it is open, and the newest combat numbers it shows.
var character_panel: PanelContainer
var character_stats: Label
var character_snapshot: Dictionary = {}
var character_tab := 0
var character_tab_buttons: Array = []
var character_title: Label
var character_body: VBoxContainer
## The details box beside the sheet, the server's last sheet, and the bag panel.
var details_panel: PanelContainer
var details_rows: VBoxContainer
var character_sheet: Dictionary = {}
var bag_panel: PanelContainer
var bag_grid: GridContainer
var bag_gold: Label
var bag_note: Label
var bag_data: Dictionary = {}
var bag_drop_mode := false
## The bag slot of the gear last tapped (EQUIP wears it), and the EQUIP button.
var bag_selected := -1
var bag_equip: Button
var bag_equip_off: Button
## What is worn (slot id -> gear view) and its Battle Power, from the items client.
var worn_data: Dictionary = {}
var worn_bp := 0
## The worn slot last tapped on the equipment tab, its details and TAKE OFF.
var worn_selected := ""
var worn_note: Label
var worn_remove: Button


func show_game_selection():
	screen = ScreenIds.Screen.GAME_SELECT
	social.set_presence("online")
	var center = app.social_page("GAMES")
	content = center
	content.add_theme_constant_override("separation", 10)
	add_title("SELECT GAME", 28, appearance.color_for("#ffe2a0"))
	add_title("Choose an Ironclad experience connected to your account.", 14, appearance.color_for("#c6d5dc"))
	var ironclad_card = PanelContainer.new()
	ironclad_card.custom_minimum_size = Vector2(0, 130)
	ironclad_card.add_theme_stylebox_override("panel", control_style(appearance.color_for("#28576b"), appearance.color_for("#ffe19a"), 8, 2))
	content.add_child(ironclad_card)
	var ironclad_box = VBoxContainer.new()
	ironclad_box.add_theme_constant_override("separation", 6)
	ironclad_card.add_child(ironclad_box)
	var ironclad_title = Label.new()
	ironclad_title.text = "IRONCLAD NEW WORLD"
	ironclad_title.add_theme_font_size_override("font_size", 18)
	ironclad_title.add_theme_color_override("font_color", appearance.color_for("#ffe19a"))
	ironclad_box.add_child(ironclad_title)
	var ironclad_desc = Label.new()
	ironclad_desc.text = "Persistent third-person survival MMORPG"
	ironclad_desc.add_theme_color_override("font_color", appearance.color_for("#c6d5dc"))
	ironclad_box.add_child(ironclad_desc)
	var ironclad_actions = HBoxContainer.new()
	ironclad_box.add_child(ironclad_actions)
	var add_game = Button.new()
	add_game.text = "REMOVE FROM SHELF" if social.has_game("ironclad-new-world") else "ADD TO MY GAMES"
	add_game.pressed.connect(toggle_game_shelf)
	ironclad_actions.add_child(add_game)
	var play_game = Button.new()
	play_game.text = "PLAY NOW"
	play_game.disabled = not social.has_game("ironclad-new-world")
	play_game.pressed.connect(show_server)
	ironclad_actions.add_child(play_game)
	var future = Button.new()
	future.text = "FUTURE IRONCLAD EXPERIENCES\nAdditional games can register here as independent modules\nCOMING SOON"
	future.custom_minimum_size = Vector2(0, 90)
	future.alignment = HORIZONTAL_ALIGNMENT_LEFT
	future.disabled = true
	future.add_theme_font_size_override("font_size", 14)
	future.add_theme_stylebox_override("normal", control_style(appearance.color_for("#17232d"), appearance.color_for("#455763"), 8, 1))
	content.add_child(future)
	add_button("BACK TO COMMUNITY", app.show_home)


func toggle_game_shelf():
	if social.has_game("ironclad-new-world"):
		social.remove_game("ironclad-new-world")
	else:
		social.add_game("ironclad-new-world")
	show_game_selection()


func show_server():
	screen = ScreenIds.Screen.SERVER
	clear_ui()
	var root = CenterContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 480)
	panel.add_theme_stylebox_override("panel", panel_style(appearance.color_for("#0d2437ee"), appearance.color_for("#d9a957")))
	root.add_child(panel)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)
	add_title("SELECT WORLD", 27, appearance.color_for("#ffe2a0"))
	add_title("Choose a ruleset before selecting your survivor.", 14, appearance.color_for("#c6d5dc"))
	var servers := [
		{"id": "Eternal", "desc": "Permanent progression • Foundry City hub", "status": "ONLINE  •  12 players"},
		{"id": "Seasonal", "desc": "Fresh seasonal economy and progression", "status": "ONLINE  •  4 players"},
		{"id": "Blitz", "desc": "Accelerated PvP ruleset", "status": "MAINTENANCE"},
		{"id": "Hardcore", "desc": "One life • Graveyard records", "status": "COMING SOON"},
	]
	for server in servers:
		var row = Button.new()
		row.text = "%s\n%s\n%s" % [server.id, server.desc, server.status]
		row.custom_minimum_size = Vector2(0, 70)
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_theme_font_size_override("font_size", 14)
		row.add_theme_stylebox_override("normal", control_style(Color("#17374a"), Color("#c99342"), 7, 2))
		row.add_theme_stylebox_override("hover", control_style(appearance.color_for("#28576b"), appearance.color_for("#ffe19a"), 7, 2))
		row.disabled = server.status == "MAINTENANCE" or server.status == "COMING SOON"
		row.pressed.connect(func(): selected_server = server.id; show_character())
		content.add_child(row)
	add_button("BACK TO GAME LIST", show_game_selection)


func show_character():
	screen = ScreenIds.Screen.CHARACTER
	clear_ui()
	var root = CenterContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 0)
	panel.add_theme_stylebox_override("panel", panel_style(appearance.color_for("#0d2437ee"), appearance.color_for("#d9a957")))
	root.add_child(panel)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	add_title("CHOOSE YOUR SURVIVOR", 25, appearance.color_for("#ffe2a0"))
	add_title("%s world • Class identity and equipment will be visible in-world." % selected_server, 14, appearance.color_for("#c6d5dc"))
	# Twelve classes in three columns, so they fit a phone screen.
	var grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	content.add_child(grid)
	for class_id in CLASSES:
		var button = Button.new()
		button.text = class_id
		button.custom_minimum_size = Vector2(190, 48)
		button.pressed.connect(func(): selected_class = class_id; show_game())
		grid.add_child(button)
	if app.solo_mode():
		add_button("BACK TO MENU", app.show_title)
	else:
		add_button("BACK TO WORLDS", show_server)


func show_game():
	screen = ScreenIds.Screen.GAME
	social.set_presence("in_game", "Ironclad New World")
	clear_ui()
	player.teleport(player.respawn_position)
	movement_enabled = true
	camera_rig.reset_view()
	# The full-screen HUD root must not swallow mouse input, or orbit/zoom never reach the camera.
	var hud = Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)
	var hp_orb = preload("res://scripts/orb.gd").new()
	hp_orb.title = "HP"
	hp_orb.tint = Color("#d84b55")
	hp_orb.position = Vector2(112, 645)
	hp_orb.z_index = 4
	hud.add_child(hp_orb)
	var mp_orb = preload("res://scripts/orb.gd").new()
	mp_orb.title = "MP"
	mp_orb.tint = Color("#4a90e2")
	mp_orb.position = Vector2(180, 645)
	mp_orb.z_index = 4
	hud.add_child(mp_orb)
	build_touch_controls(hud)
	status = Label.new()
	status.text = "Foundry City  •  Safe settlement  •  World: Eternal"
	status.position = Vector2(20, 20)
	## Kept for the modules that write the current place into it, but not shown: the left side
	## of the screen stays clear.
	status.visible = false
	status.add_theme_color_override("font_outline_color", Color("#0d2437"))
	status.add_theme_constant_override("outline_size", 5)
	status.add_theme_color_override("font_color", appearance.color_for("#c6d5dc"))
	hud.add_child(status)
	var environment = app.world_builder.environment_provider
	if environment != null and environment.has_method("build_map"):
		environment.build_map(hud, player, status)
	else:
		add_hud_panel(hud, Vector2(1010, 20), Vector2(250, 150), "SHARKTOOTH ISLAND", "MINIMAP\nFoundry City\nSafe settlement\nN  •  3,500m world")
	add_hud_panel(hud, Vector2(1010, 185), Vector2(230, 112), "PARTY", "Solo expedition\nInvite players from Social")
	## The party list is locked to the right edge of the screen, under MENU, whatever the width.
	var party: Control = hud.get_child(hud.get_child_count() - 1)
	party.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	party.offset_left = -HudLayout.PARTY_WIDTH
	party.offset_right = 0.0
	party.offset_top = HudLayout.party_top()
	party.offset_bottom = HudLayout.party_top() + 112.0
	## See-through: no fill and no border, so the world shows behind it; the text keeps a dark
	## outline so it stays readable over bright ground.
	var clear: StyleBoxFlat = party.get_theme_stylebox("panel").duplicate()
	clear.bg_color = Color(0, 0, 0, 0)
	clear.set_border_width_all(0)
	clear.shadow_size = 0
	party.add_theme_stylebox_override("panel", clear)
	for text: Label in party.find_children("*", "Label", true, false):
		text.add_theme_color_override("font_outline_color", Color("#0d2437"))
		text.add_theme_constant_override("outline_size", 5)
	app.event_bus.publish("chat.line", {"channel": "World", "text": "Welcome to Foundry City"})
	app.event_bus.publish("chat.line", {"channel": "System", "text": "Wilderness routes are open"})
	var view: Vector2 = hud.get_viewport_rect().size
	var bar := HudLayout.bar_rect(view)
	var slot_size := HudLayout.slot_size(view)
	app.hotbar_rect = bar
	var action = PanelContainer.new()
	action.position = bar.position
	action.custom_minimum_size = bar.size
	var action_style = panel_style(Color("#0d2437f2"), appearance.color_for("#d9a957"))
	action_style.set_content_margin_all(HudLayout.PAD)
	action.add_theme_stylebox_override("panel", action_style)
	hud.add_child(action)
	var action_row = HBoxContainer.new()
	action_row.add_theme_constant_override("separation", int(HudLayout.GAP))
	action_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	action.add_child(action_row)
	app.hotbar_slots = []
	for index in range(1, HudLayout.SLOTS + 1):
		var slot = Button.new()
		slot.text = str(index % 10)
		slot.custom_minimum_size = slot_size
		slot.focus_mode = Control.FOCUS_NONE
		slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slot.alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.add_theme_font_size_override("font_size", 20)
		slot.add_theme_color_override("font_color", Color("#f6e7bf"))
		slot.add_theme_stylebox_override("normal", control_style(Color("#17374a"), Color("#c99342"), 8, 2))
		slot.add_theme_stylebox_override("hover", control_style(appearance.color_for("#28576b"), appearance.color_for("#ffe19a"), 8, 2))
		slot.add_theme_stylebox_override("pressed", control_style(Color("#0a2230"), appearance.color_for("#ffe19a"), 8, 3))
		action_row.add_child(slot)
		app.hotbar_slots.append(slot)
	game_hud = hud
	var menu_button := Button.new()
	menu_button.text = "MENU"
	menu_button.focus_mode = Control.FOCUS_NONE
	menu_button.size = HudLayout.MENU_BUTTON
	menu_button.position = HudLayout.menu_button_rect(view).position
	menu_button.add_theme_font_size_override("font_size", 16)
	menu_button.add_theme_stylebox_override("normal", control_style(Color("#17374a"), Color("#c99342"), 8, 2))
	menu_button.add_theme_stylebox_override("hover", control_style(appearance.color_for("#28576b"), appearance.color_for("#ffe19a"), 8, 2))
	menu_button.add_theme_stylebox_override("pressed", control_style(Color("#0a2230"), appearance.color_for("#ffe19a"), 8, 3))
	menu_button.pressed.connect(func(): toggle_menu_panel(hud))
	hud.add_child(menu_button)
	var escape := EscapeKey.new()
	escape.on_escape = on_escape
	hud.add_child(escape)
	## The big life orb at the left end of the hotbar and the mana orb at its right end.
	var orb := HudLayout.orb_space(view)
	hp_orb.set_diameter(orb)
	mp_orb.set_diameter(orb)
	var spots := HudLayout.orbs_at(view)
	hp_orb.position = spots[0]
	mp_orb.position = spots[1]
	## A resized window keeps the hotbar and orbs centred on the bottom edge and MENU under the map.
	var recentre := func():
		var now: Vector2 = hud.get_viewport_rect().size
		action.position = HudLayout.bar_rect(now).position
		menu_button.position = HudLayout.menu_button_rect(now).position
		var places := HudLayout.orbs_at(now)
		hp_orb.position = places[0]
		mp_orb.position = places[1]
	hud.resized.connect(recentre)


## The rows of the menu, top to bottom. SKILLS and SYSTEM have no screen yet.
const MENU_OPTIONS := ["CHARACTER", "BAG", "SKILLS", "SOCIAL", "SYSTEM"]


## MENU (or Esc) opens the menu under the minimap; pressing it again closes it.
func toggle_menu_panel(hud: Control) -> void:
	if is_instance_valid(menu_panel):
		close_menu_panel()
		return
	close_bag_panel()
	var rect := HudLayout.menu_panel_rect(hud.get_viewport_rect().size)
	menu_panel = PanelContainer.new()
	menu_panel.position = rect.position
	menu_panel.custom_minimum_size = rect.size
	menu_panel.z_index = 40
	var style = panel_style(Color("#0d2437f2"), appearance.color_for("#ffe19a"))
	style.set_content_margin_all(HudLayout.GAP)
	menu_panel.add_theme_stylebox_override("panel", style)
	hud.add_child(menu_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(HudLayout.GAP))
	menu_panel.add_child(column)
	for title: String in MENU_OPTIONS:
		var button := Button.new()
		button.text = title
		button.custom_minimum_size.y = HudLayout.TOUCH_MIN
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 15)
		button.add_theme_stylebox_override("normal", control_style(Color("#17374a"), Color("#c99342"), 8, 2))
		button.add_theme_stylebox_override("hover", control_style(appearance.color_for("#28576b"), appearance.color_for("#ffe19a"), 8, 2))
		button.add_theme_stylebox_override("pressed", control_style(Color("#0a2230"), appearance.color_for("#ffe19a"), 8, 3))
		button.pressed.connect(func(): open_menu_option(hud, title))
		column.add_child(button)


func open_menu_option(hud: Control, title: String) -> void:
	match title:
		"CHARACTER":
			close_menu_panel()
			toggle_character_panel(hud)
		"BAG":
			close_menu_panel()
			toggle_bag_panel(hud)
		"SOCIAL":
			toggle_social_flyout(hud)


func close_menu_panel() -> void:
	if is_instance_valid(social_flyout):
		social_flyout.queue_free()
	social_flyout = null
	if is_instance_valid(menu_panel):
		menu_panel.queue_free()
	menu_panel = null


## True while any menu or panel is open.
func any_panel_open() -> bool:
	for node in [menu_panel, social_flyout, character_panel, details_panel, bag_panel]:
		if is_instance_valid(node):
			return true
	return false


## Esc: while an attack is running it only stops the attack (combat does that); otherwise it
## closes whatever is open, or opens the menu when nothing is.
func on_escape() -> void:
	if not is_instance_valid(game_hud) or screen != ScreenIds.Screen.GAME:
		return
	var combat = app.module_manager.modules.get("combat", {}).get("provider") if app.module_manager != null else null
	if combat != null and combat.get("attacking") == true:
		return
	if any_panel_open():
		close_menu_panel()
		close_character_panel()
		close_bag_panel()
	else:
		toggle_menu_panel(game_hud)


## Hands Esc presses to the game screen. A node of its own, because the screens are not nodes.
class EscapeKey extends Node:
	var on_escape: Callable

	func _unhandled_key_input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			on_escape.call()


## The options in the SOCIAL pop-up, top to bottom: label and action name.
const SOCIAL_OPTIONS := [["PROFILE", "profile"], ["MESSENGER", "messenger"], ["FRIENDS", "friends"], ["GUILD", "guild"]]


## SOCIAL opens a box of options right above it; pressing SOCIAL again (or an option) closes
## it. MESSENGER shows or hides the floating buddy list, which has its own close buttons.
## PROFILE and FRIENDS are the full community pages, and GUILD is still in development.
func toggle_social_flyout(hud: Control) -> void:
	if is_instance_valid(social_flyout):
		social_flyout.queue_free()
		social_flyout = null
		return
	var view: Vector2 = hud.get_viewport_rect().size
	var rect := HudLayout.flyout_rect(view, 3, SOCIAL_OPTIONS.size())
	social_flyout = PanelContainer.new()
	social_flyout.position = rect.position
	social_flyout.custom_minimum_size = rect.size
	var fly_style = panel_style(Color("#0d2437f2"), appearance.color_for("#ffe19a"))
	fly_style.set_content_margin_all(HudLayout.GAP)
	social_flyout.add_theme_stylebox_override("panel", fly_style)
	hud.add_child(social_flyout)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(HudLayout.GAP))
	social_flyout.add_child(column)
	for option in SOCIAL_OPTIONS:
		var button := Button.new()
		button.text = option[0]
		button.custom_minimum_size.y = HudLayout.TOUCH_MIN
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 14)
		button.add_theme_stylebox_override("normal", control_style(Color("#17374a"), Color("#c99342"), 8, 2))
		button.add_theme_stylebox_override("pressed", control_style(Color("#0a2230"), appearance.color_for("#ffe19a"), 8, 3))
		var action: String = option[1]
		button.pressed.connect(func(): run_social_option(action))
		column.add_child(button)


## The twelve playable classes, as the server's combat module names them.
const CLASSES := ["Warrior", "Trojan", "Archer", "Mage", "Paladin", "Assassin",
	"Cleric", "Monk", "Duelist", "Dragon Warrior", "Windwalker", "Thunderstriker"]
## The ten equipment slots on the character sheet (the server's slot ids), left column then right.
const EQUIPMENT_LEFT := ["head", "shoulders", "chassis", "arms", "hands"]
const EQUIPMENT_RIGHT := ["weapon", "offhand", "module", "legs", "drive"]
const SLOT_NAMES := {"head": "HEAD", "chassis": "CHEST", "shoulders": "SHOULDERS", "arms": "ARMS", "hands": "HANDS",
	"legs": "LEGS", "drive": "BOOTS", "offhand": "OFF-HAND", "module": "AMULET", "weapon": "WEAPON"}
## The four tabs down the left edge of the sheet: glyph, name.
const SHEET_TABS := [["☻", "CHARACTER"], ["▣", "EQUIPMENT"], ["⚔", "WEAPON SKILLS"], ["✦", "CLASS SKILLS"]]
const ATTRIBUTE_NAMES := ["strength", "dexterity", "intelligence", "willpower"]
const CLASS_SKILLS := ["shock_burst", "repair_pulse", "phase_drive"]


## CHARACTER opens (or closes) the character sheet docked on the left: a tab rail, the open tab
## and a big CLOSE.
func toggle_character_panel(hud: Control) -> void:
	if is_instance_valid(character_panel):
		close_character_panel()
		return
	if is_instance_valid(social_flyout):
		social_flyout.queue_free()
		social_flyout = null
	var rect := HudLayout.character_rect(hud.get_viewport_rect().size)
	character_panel = PanelContainer.new()
	character_panel.position = rect.position
	character_panel.z_index = 50
	character_panel.custom_minimum_size = rect.size
	var frame = panel_style(Color("#0d2437f5"), appearance.color_for("#ffe19a"))
	frame.set_content_margin_all(10)
	character_panel.add_theme_stylebox_override("panel", frame)
	hud.add_child(character_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	character_panel.add_child(row)
	var rail := VBoxContainer.new()
	rail.add_theme_constant_override("separation", 8)
	row.add_child(rail)
	character_tab_buttons = []
	for index in SHEET_TABS.size():
		var tab := Button.new()
		tab.text = SHEET_TABS[index][0]
		tab.tooltip_text = SHEET_TABS[index][1]
		tab.custom_minimum_size = Vector2(HudLayout.TOUCH_MIN, HudLayout.TOUCH_MIN)
		tab.focus_mode = Control.FOCUS_NONE
		tab.add_theme_font_size_override("font_size", 24)
		tab.pressed.connect(func(): show_character_tab(index))
		rail.add_child(tab)
		character_tab_buttons.append(tab)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	row.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	character_title = Label.new()
	character_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	character_title.add_theme_font_size_override("font_size", 18)
	character_title.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
	head.add_child(character_title)
	head.add_child(sheet_button("✕", close_character_panel, Vector2(HudLayout.TOUCH_MIN, HudLayout.TOUCH_MIN)))
	character_body = VBoxContainer.new()
	character_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	character_body.add_theme_constant_override("separation", 6)
	column.add_child(character_body)
	var note := Label.new()
	note.text = "Equipment and items arrive with crafting."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.visible = false
	note.add_theme_color_override("font_color", appearance.color_for("#c6d5dc"))
	column.add_child(note)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	column.add_child(bottom)
	bottom.add_child(sheet_button("DETAILS", func(): toggle_details_panel(hud), Vector2(0, HudLayout.TOUCH_MIN)))
	bottom.add_child(sheet_button("HELP", func(): note.visible = not note.visible, Vector2(0, HudLayout.TOUCH_MIN)))
	bottom.add_child(sheet_button("CLOSE", close_character_panel, Vector2(0, HudLayout.TOUCH_MIN)))
	app.event_bus.published.connect(on_character_event)
	app.event_bus.publish("combat.sheet_request", {})
	app.event_bus.publish("items.request", {})
	show_character_tab(0)


## Opens one tab of the character sheet (0 character, 1 equipment, 2 weapon skills, 3 class skills).
func show_character_tab(index: int) -> void:
	if not is_instance_valid(character_body):
		return
	character_tab = index
	character_stats = null
	for child in character_body.get_children():
		child.queue_free()
	for number in character_tab_buttons.size():
		var tab: Button = character_tab_buttons[number]
		tab.add_theme_stylebox_override("normal", control_style(Color("#28576b") if number == index else Color("#17374a"), appearance.color_for("#ffe19a") if number == index else Color("#c99342"), 8, 2))
	var guild := "—"
	var name_text := "Survivor-01"
	character_title.text = "%s\n%s" % [name_text, SHEET_TABS[index][1]]
	match index:
		0:
			build_character_tab(guild)
		1:
			build_equipment_tab()
		2:
			add_sheet_line(character_body, "No weapon skills yet.", Color("#c6d5dc"))
			add_sheet_line(character_body, "They arrive with weapons and crafting.", Color("#7f9aa8"))
		3:
			for number in CLASS_SKILLS.size():
				var left := float(character_snapshot.get("cd", {}).get(CLASS_SKILLS[number], 0.0))
				add_sheet_line(character_body, "%d   %s%s" % [number + 1, str(CLASS_SKILLS[number]).replace("_", " ").capitalize(), "   (%ds)" % int(ceilf(left)) if left > 0.0 else ""], Color.WHITE)
			var passives: Variant = character_snapshot.get("passives", [])
			if passives is Array and not passives.is_empty():
				add_sheet_line(character_body, "Passive", appearance.color_for("#ffe2a0"))
				for passive in passives:
					add_sheet_line(character_body, str(passive).replace("_", " ").capitalize(), Color.WHITE)
			add_sheet_line(character_body, "Tap hotbar slots 1-3 to cast.", Color("#7f9aa8"))


func add_sheet_line(parent: Control, text: String, color: Color) -> void:
	var line := Label.new()
	line.text = text
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_size_override("font_size", 16)
	line.add_theme_color_override("font_color", color)
	parent.add_child(line)


## The character tab: who you are, life and energy, the four attributes with + buttons for the
## points earned by rebirth, and REBIRTH once the level allows it.
func build_character_tab(guild: String) -> void:
	var sheet := character_sheet
	var points := int(sheet.get("points", 0))
	add_sheet_line(character_body, "Guild  %s" % guild, Color("#c6d5dc"))
	add_sheet_line(character_body, "Rebirths  %d" % int(sheet.get("rebirths", 0)), Color("#c6d5dc"))
	character_stats = Label.new()
	character_stats.add_theme_font_size_override("font_size", 16)
	character_body.add_child(character_stats)
	refresh_character_stats()
	add_sheet_line(character_body, "Attribute points  %d" % points, appearance.color_for("#ffe2a0"))
	var attributes: Dictionary = sheet.get("attributes", {})
	for attribute in ATTRIBUTE_NAMES:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		character_body.add_child(line)
		var name_label := Label.new()
		name_label.text = str(attribute).capitalize()
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.add_theme_font_size_override("font_size", 16)
		line.add_child(name_label)
		var value_label := Label.new()
		value_label.text = SheetModel.number(float(attributes[attribute])) if attributes.has(attribute) else "–"
		value_label.add_theme_font_size_override("font_size", 16)
		line.add_child(value_label)
		var plus := sheet_button("+", func(): app.event_bus.publish("combat.allocate", {"attribute": attribute}), Vector2(HudLayout.TOUCH_MIN, 44))
		plus.disabled = points <= 0
		line.add_child(plus)
	if int(sheet.get("level", 0)) >= int(sheet.get("rebirth_level", 999999)):
		character_body.add_child(sheet_button("REBIRTH", func(): app.event_bus.publish("combat.rebirth", {}), Vector2(0, HudLayout.TOUCH_MIN)))


## The equipment tab: five slots each side of the figure, the Battle Power of what is worn, and the
## details of the slot last tapped with TAKE OFF.
func build_equipment_tab() -> void:
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	character_body.add_child(body)
	body.add_child(equipment_column(EQUIPMENT_LEFT))
	var figure := PanelContainer.new()
	figure.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	figure.add_theme_stylebox_override("panel", control_style(Color("#081a28"), Color("#28576b"), 8, 2))
	body.add_child(figure)
	var shape := Label.new()
	shape.text = "☗\nBP %d" % worn_bp
	shape.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shape.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shape.add_theme_font_size_override("font_size", 28)
	shape.add_theme_color_override("font_color", Color("#7f9aa8"))
	figure.add_child(shape)
	body.add_child(equipment_column(EQUIPMENT_RIGHT))
	# The details scroll in whatever room is left, so a long item never pushes the buttons off screen.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 48
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	character_body.add_child(scroll)
	worn_note = Label.new()
	worn_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	worn_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	worn_note.add_theme_font_size_override("font_size", 13)
	worn_note.add_theme_color_override("font_color", appearance.color_for("#c6d5dc"))
	worn_note.text = "Tap a slot to see what is worn there."
	scroll.add_child(worn_note)
	worn_remove = sheet_button("TAKE OFF", func(): app.event_bus.publish("items.unequip", {"worn": worn_selected}), Vector2(0, HudLayout.TOUCH_MIN))
	worn_remove.visible = false
	character_body.add_child(worn_remove)
	if worn_data.has(worn_selected):
		show_worn(worn_selected)


func equipment_column(slots: Array) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	for slot_id: String in slots:
		var entry: Dictionary = worn_data.get(slot_id, {})
		var cell := PanelContainer.new()
		cell.custom_minimum_size = Vector2(64, 56)
		var border := Color(str(entry.get("color", "#c99342"))) if not entry.is_empty() else Color("#c99342")
		cell.add_theme_stylebox_override("panel", control_style(Color("#17374a"), border, 8, 3 if not entry.is_empty() else 2))
		var caption := Label.new()
		var icon := item_icon(entry)
		if icon != null:
			cell.add_child(icon)
			caption.text = "Lv %d" % int(entry.get("level", 1))
			caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			caption.add_theme_color_override("font_outline_color", Color.BLACK)
			caption.add_theme_constant_override("outline_size", 4)
		else:
			caption.text = SLOT_NAMES.get(slot_id, slot_id) if entry.is_empty() else "%s\nLv %d" % [SLOT_NAMES.get(slot_id, slot_id), int(entry.get("level", 1))]
			caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.add_theme_font_size_override("font_size", 10)
		caption.add_theme_color_override("font_color", border if not entry.is_empty() else Color("#7f9aa8"))
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(caption)
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		cell.gui_input.connect(func(event): if pressed_event(event): show_worn(slot_id))
		column.add_child(cell)
	return column


## Shows what is worn in `slot_id`, with TAKE OFF when something is.
func show_worn(slot_id: String) -> void:
	worn_selected = slot_id
	if not is_instance_valid(worn_note):
		return
	var entry: Dictionary = worn_data.get(slot_id, {})
	worn_note.text = "%s: nothing worn. Tap gear in the BAG to wear it." % SLOT_NAMES.get(slot_id, slot_id) if entry.is_empty() else gear_details(entry)
	worn_remove.visible = not entry.is_empty()


## The picture for an item view that carries an "icon" path (the items module adds it), or null.
static func item_icon(entry: Dictionary) -> TextureRect:
	var path := str(entry.get("icon", ""))
	if path.is_empty() or not path.begins_with("res://") or not ResourceLoader.exists(path):
		return null
	var picture := TextureRect.new()
	picture.texture = load(path)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


static func pressed_event(event: InputEvent) -> bool:
	return (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and event.pressed)


func sheet_button(text: String, action: Callable, minimum: Vector2) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = minimum
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL if minimum.x == 0.0 else Control.SIZE_SHRINK_END
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_stylebox_override("normal", control_style(Color("#17374a"), Color("#c99342"), 8, 2))
	button.add_theme_stylebox_override("pressed", control_style(Color("#0a2230"), appearance.color_for("#ffe19a"), 8, 3))
	button.pressed.connect(action)
	return button


func close_character_panel() -> void:
	close_details_panel()
	if is_instance_valid(character_panel):
		character_panel.queue_free()
	character_panel = null
	if app.event_bus.published.is_connected(on_character_event):
		app.event_bus.published.disconnect(on_character_event)


## Keeps the numbers on the sheet current from the combat client's snapshots.
func on_character_event(topic: String, payload: Dictionary) -> void:
	if topic == "combat.snapshot" and payload.get("me") is Dictionary:
		character_snapshot = payload["me"]
		refresh_character_stats()
	elif topic == "combat.sheet":
		character_sheet = payload
		refresh_details()
		if is_instance_valid(character_panel) and character_tab == 0:
			show_character_tab(0)
	elif topic == "items.worn":
		worn_data = payload.get("slots", {})
		worn_bp = int(payload.get("bp", 0))
		if is_instance_valid(character_panel) and character_tab == 1:
			show_character_tab(1)
	elif topic == "items.notice" and is_instance_valid(worn_note):
		worn_note.text = str(payload.get("text", ""))


## DETAILS opens the full stats box beside the sheet (asking the server for the numbers).
func toggle_details_panel(hud: Control) -> void:
	if is_instance_valid(details_panel):
		close_details_panel()
		return
	var rect := HudLayout.details_rect(hud.get_viewport_rect().size)
	details_panel = PanelContainer.new()
	details_panel.position = rect.position
	details_panel.z_index = 50
	details_panel.custom_minimum_size = rect.size
	var frame = panel_style(Color("#0d2437f5"), appearance.color_for("#ffe19a"))
	frame.set_content_margin_all(10)
	details_panel.add_theme_stylebox_override("panel", frame)
	hud.add_child(details_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	details_panel.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var title := Label.new()
	title.text = "DETAILS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
	head.add_child(title)
	head.add_child(sheet_button("✕", close_details_panel, Vector2(HudLayout.TOUCH_MIN, HudLayout.TOUCH_MIN)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	details_rows = VBoxContainer.new()
	details_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details_rows.add_theme_constant_override("separation", 2)
	scroll.add_child(details_rows)
	app.event_bus.publish("combat.sheet_request", {})
	refresh_details()


func close_details_panel() -> void:
	if is_instance_valid(details_panel):
		details_panel.queue_free()
	details_panel = null
	details_rows = null


func refresh_details() -> void:
	if not is_instance_valid(details_rows):
		return
	for child in details_rows.get_children():
		child.queue_free()
	var rows: Array = SheetModel.rows(character_sheet)
	if rows.is_empty():
		var wait := Label.new()
		wait.text = "Loading…  (needs the world connection)"
		wait.add_theme_color_override("font_color", appearance.color_for("#c6d5dc"))
		details_rows.add_child(wait)
		return
	for row in rows:
		if row[0] == "":
			var gap := Control.new()
			gap.custom_minimum_size.y = 8
			details_rows.add_child(gap)
			continue
		var line := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = row[0]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.add_theme_font_size_override("font_size", 15)
		name_label.add_theme_color_override("font_color", appearance.color_for("#c6d5dc"))
		var value_label := Label.new()
		value_label.text = row[1]
		value_label.add_theme_font_size_override("font_size", 15)
		line.add_child(name_label)
		line.add_child(value_label)
		details_rows.add_child(line)


## BAG opens the item grid docked on the right. Nothing can be carried yet (items arrive with
## crafting), so every slot is empty.
const BAG_COLUMNS := 6
const BAG_ROWS := 5


func toggle_bag_panel(hud: Control) -> void:
	if is_instance_valid(bag_panel):
		close_bag_panel()
		return
	if is_instance_valid(social_flyout):
		social_flyout.queue_free()
		social_flyout = null
	var rect := HudLayout.inventory_rect(hud.get_viewport_rect().size)
	bag_panel = PanelContainer.new()
	bag_panel.position = rect.position
	bag_panel.z_index = 50
	bag_panel.custom_minimum_size = rect.size
	var frame = panel_style(Color("#0d2437f5"), appearance.color_for("#ffe19a"))
	frame.set_content_margin_all(10)
	bag_panel.add_theme_stylebox_override("panel", frame)
	hud.add_child(bag_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	bag_panel.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var title := Label.new()
	title.text = "BAG"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
	head.add_child(title)
	head.add_child(sheet_button("✕", close_bag_panel, Vector2(HudLayout.TOUCH_MIN, HudLayout.TOUCH_MIN)))
	var grid := GridContainer.new()
	grid.columns = BAG_COLUMNS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	column.add_child(grid)
	bag_grid = grid
	var gold := Label.new()
	gold.add_theme_font_size_override("font_size", 16)
	gold.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
	column.add_child(gold)
	bag_gold = gold
	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", appearance.color_for("#c6d5dc"))
	column.add_child(note)
	bag_note = note
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	column.add_child(bottom)
	bag_equip = sheet_button("EQUIP", func(): app.event_bus.publish("items.equip", {"slot": bag_selected}), Vector2(0, HudLayout.TOUCH_MIN))
	bag_equip.visible = false
	bottom.add_child(bag_equip)
	# A one-handed weapon can also go in the off-hand, for classes that dual wield.
	bag_equip_off = sheet_button("OFF-HAND", func(): app.event_bus.publish("items.equip", {"slot": bag_selected, "hand": "off"}), Vector2(0, HudLayout.TOUCH_MIN))
	bag_equip_off.visible = false
	bottom.add_child(bag_equip_off)
	var drop := sheet_button("DROP 1", func(): set_bag_drop_mode(not bag_drop_mode), Vector2(0, HudLayout.TOUCH_MIN))
	bottom.add_child(drop)
	bottom.add_child(sheet_button("CLOSE", close_bag_panel, Vector2(0, HudLayout.TOUCH_MIN)))
	bag_drop_mode = false
	if not app.event_bus.published.is_connected(on_bag_event):
		app.event_bus.published.connect(on_bag_event)
	refresh_bag()
	app.event_bus.publish("items.request", {})


## Draws the bag from the newest copy the server sent: one cell per slot of capacity.
func refresh_bag() -> void:
	if not is_instance_valid(bag_grid):
		return
	for child in bag_grid.get_children():
		child.queue_free()
	var slots: Array = bag_data.get("slots", [])
	var cells: int = maxi(BAG_COLUMNS * BAG_ROWS, int(bag_data.get("capacity", 0)))
	for index in cells:
		var entry: Dictionary = {}
		for slot in slots:
			if slot is Dictionary and int(slot.get("slot", -1)) == index:
				entry = slot
		var cell := PanelContainer.new()
		cell.custom_minimum_size = Vector2(48, 48)
		var border := Color("#28576b")
		if not entry.is_empty():
			border = Color(str(entry.get("color", "#ffffff")))
		cell.add_theme_stylebox_override("panel", control_style(Color("#102b3a"), border, 6, 2))
		bag_grid.add_child(cell)
		if entry.is_empty():
			continue
		var label := Label.new()
		var icon := item_icon(entry)
		if icon != null:
			cell.add_child(icon)
			label.text = str(int(entry.get("level", 1)))
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			label.add_theme_color_override("font_outline_color", Color.BLACK)
			label.add_theme_constant_override("outline_size", 4)
		elif entry.get("type") == "gear":
			label.text = "%s\nLv %d" % [str(entry.get("slot_name", "Gear")).left(8), int(entry.get("level", 1))]
		else:
			label.text = "%s\n%d" % [str(entry.get("name", "?")).left(6), int(entry.get("qty", 1))]
		label.add_theme_font_size_override("font_size", 11)
		label.add_theme_color_override("font_color", border)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(label)
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		cell.gui_input.connect(func(event): on_bag_cell_input(event, index))
	if is_instance_valid(bag_gold):
		bag_gold.text = "Gold  %d" % int(bag_data.get("gold", 0))


func on_bag_cell_input(event: InputEvent, slot: int) -> void:
	var pressed: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and event.pressed)
	if not pressed:
		return
	if not bag_drop_mode and is_instance_valid(bag_note):
		for entry in bag_data.get("slots", []):
			if entry is Dictionary and int(entry.get("slot", -1)) == slot and entry.get("type") == "gear":
				bag_note.text = gear_details(entry)
				bag_selected = slot
				if is_instance_valid(bag_equip):
					bag_equip.visible = true
				if is_instance_valid(bag_equip_off):
					bag_equip_off.visible = entry.get("gear_slot") == "weapon" and int(entry.get("hands", 1)) == 1
				return
	app.event_bus.publish("items.discard" if bag_drop_mode else "items.use", {"slot": slot, "qty": 1})


## The lines shown for a piece of gear tapped in the bag.
static func gear_details(entry: Dictionary) -> String:
	var lines: Array = ["%s  (%s %s)" % [entry.get("name", ""), entry.get("rarity_name", ""), entry.get("slot_name", "")],
		"Item level %d  •  %s %d  •  BP %d" % [int(entry.get("level", 1)), entry.get("base_name", ""), int(entry.get("base", 0)), int(entry.get("bp", 0))]]
	lines.append_array(entry.get("lines", []))
	if not str(entry.get("class", "")).is_empty():
		lines.append("Requires %s" % entry["class"])
	lines.append("Sells for %d gold" % int(entry.get("sell", 0)))
	return "\n".join(lines)


func set_bag_drop_mode(on: bool) -> void:
	bag_drop_mode = on
	if is_instance_valid(bag_note):
		bag_note.text = "Tap an item to throw one away." if on else ""


func on_bag_event(topic: String, payload: Dictionary) -> void:
	if topic == "items.bag":
		bag_data = payload
		bag_selected = -1
		for button in [bag_equip, bag_equip_off]:
			if is_instance_valid(button):
				button.visible = false
		refresh_bag()
	elif topic == "items.notice" and is_instance_valid(bag_note):
		bag_note.text = str(payload.get("text", ""))


func close_bag_panel() -> void:
	if app != null and app.event_bus.published.is_connected(on_bag_event):
		app.event_bus.published.disconnect(on_bag_event)
	if is_instance_valid(bag_panel):
		bag_panel.queue_free()
	bag_panel = null


func refresh_character_stats() -> void:
	if not is_instance_valid(character_stats):
		return
	var me := character_snapshot
	if me.is_empty():
		character_stats.text = "Life  –\nEnergy  –"
		return
	character_stats.text = "Level %d\nLife  %d / %d\nEnergy  %d / %d" % [int(me.get("lvl", 1)), int(me.get("hp", 0)), int(me.get("max", 0)), int(me.get("en", 0)), int(me.get("enmax", 0))]


func run_social_option(action: String) -> void:
	close_menu_panel()
	var messenger = app.messenger_desktop
	match action:
		"messenger":
			if messenger != null and messenger.active():
				messenger.toggle_buddy_list()
			else:
				app.event_bus.publish("chat.line", {"channel": "System", "text": "Messenger needs a signed-in account"})
		"profile":
			app.show_profile()
		"friends":
			app.show_friends()
		_:
			app.event_bus.publish("chat.line", {"channel": "System", "text": "Guilds are in development"})


func build_touch_controls(parent:Control):
	if app.touch_controls_on():
		add_jump_button(parent)
		return
	# Compact hold-to-move pad for Android clients without a physical keyboard.
	var pad = PanelContainer.new()
	pad.position = Vector2(320, 516)
	pad.custom_minimum_size = Vector2(150, 120)
	pad.add_theme_stylebox_override("panel", control_style(Color("#0d2437d9"), appearance.color_for("#d9a957"), 10, 2))
	parent.add_child(pad)
	var grid = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	pad.add_child(grid)
	var blank_top = Control.new()
	blank_top.custom_minimum_size = Vector2(42, 32)
	grid.add_child(blank_top)
	add_move_button(grid, "▲", Vector2.UP)
	var blank_top_right = Control.new()
	blank_top_right.custom_minimum_size = Vector2(42, 32)
	grid.add_child(blank_top_right)
	add_move_button(grid, "◀", Vector2.LEFT)
	var center = Label.new()
	center.text = "MOVE"
	center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	center.custom_minimum_size = Vector2(42, 32)
	center.add_theme_font_size_override("font_size", 9)
	center.add_theme_color_override("font_color", appearance.color_for("#c6d5dc"))
	grid.add_child(center)
	add_move_button(grid, "▶", Vector2.RIGHT)
	var blank_bottom_left = Control.new()
	blank_bottom_left.custom_minimum_size = Vector2(42, 32)
	grid.add_child(blank_bottom_left)
	add_move_button(grid, "▼", Vector2.DOWN)
	var blank_bottom_right = Control.new()
	blank_bottom_right.custom_minimum_size = Vector2(42, 32)
	grid.add_child(blank_bottom_right)
	add_jump_button(parent)


func add_jump_button(parent:Control):
	var button = Button.new()
	button.text = "JUMP"
	var rect := HudLayout.jump_rect(parent.get_viewport_rect().size)
	button.position = rect.position if app.touch_controls_on() else Vector2(480, 532)
	button.custom_minimum_size = rect.size if app.touch_controls_on() else Vector2(64, 56)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 18 if app.touch_controls_on() else 11)
	button.add_theme_stylebox_override("normal", control_style(Color("#17374a"), Color("#c99342"), 12, 2))
	button.add_theme_stylebox_override("pressed", control_style(Color("#0a2230"), appearance.color_for("#ffe19a"), 12, 3))
	button.pressed.connect(func(): player.request_jump())
	parent.add_child(button)


func add_move_button(parent:Container, caption: String, direction:Vector2):
	var button = Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(42, 32)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_stylebox_override("normal", control_style(Color("#17374a"), Color("#c99342"), 6, 1))
	button.add_theme_stylebox_override("pressed", control_style(appearance.color_for("#28576b"), appearance.color_for("#ffe19a"), 6, 2))
	button.button_down.connect(func(): touch_move = direction)
	button.button_up.connect(func(): if touch_move == direction: touch_move = Vector2.ZERO)
	parent.add_child(button)
