extends "res://scripts/screens/screen_base.gd"
## Game selection, server and character choice, the in-game HUD and touch controls.

const HudLayout := preload("res://scripts/screens/hud_layout.gd")

## The pop-up above the SOCIAL button, while it is open.
var social_flyout: PanelContainer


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
	panel.custom_minimum_size = Vector2(560, 520)
	panel.add_theme_stylebox_override("panel", panel_style(appearance.color_for("#0d2437ee"), appearance.color_for("#d9a957")))
	root.add_child(panel)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	add_title("CHOOSE YOUR SURVIVOR", 25, appearance.color_for("#ffe2a0"))
	add_title("%s world • Class identity and equipment will be visible in-world." % selected_server, 14, appearance.color_for("#c6d5dc"))
	for class_id in ["Warrior", "Trojan", "Archer", "Mage", "Paladin", "Assassin"]:
		var button = Button.new()
		button.text = class_id
		button.custom_minimum_size.y = 44
		button.pressed.connect(func(): selected_class = class_id; show_game())
		content.add_child(button)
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
	var plate = PanelContainer.new()
	plate.position = Vector2(20, 20)
	plate.custom_minimum_size = Vector2(250, 86)
	plate.add_theme_stylebox_override("panel", panel_style(Color("#0d2437e8"), appearance.color_for("#d9a957")))
	hud.add_child(plate)
	var label = Label.new()
	label.text = "Survivor-01\nLEVEL 1  " + selected_class + "\nHP 100 / 100"
	label.add_theme_font_size_override("font_size", 17)
	plate.add_child(label)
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
	var help = Label.new()
	help.text = "WASD Move  •  Shift Sprint  •  Space Jump\nRight-drag Orbit  •  Wheel Zoom"
	help.position = Vector2(20, 152)
	help.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
	help.add_theme_color_override("font_outline_color", Color("#0d2437"))
	help.add_theme_constant_override("outline_size", 5)
	hud.add_child(help)
	build_touch_controls(hud)
	status = Label.new()
	status.text = "Foundry City  •  Safe settlement  •  World: Eternal"
	status.position = Vector2(20, 115)
	status.add_theme_color_override("font_color", appearance.color_for("#c6d5dc"))
	hud.add_child(status)
	var environment = app.world_builder.environment_provider
	if environment != null and environment.has_method("build_map"):
		environment.build_map(hud, player, status)
	else:
		add_hud_panel(hud, Vector2(1010, 20), Vector2(250, 150), "SHARKTOOTH ISLAND", "MINIMAP\nFoundry City\nSafe settlement\nN  •  3,500m world")
	add_hud_panel(hud, Vector2(1010, 185), Vector2(230, 112), "PARTY", "Solo expedition\nInvite players from Social")
	## The party list stays on the right edge, under the map, whatever the screen width.
	var party: Control = hud.get_child(hud.get_child_count() - 1)
	var dock_party := func(): party.position = Vector2(hud.size.x - 230 - 20, 186)
	dock_party.call()
	hud.resized.connect(dock_party)
	app.event_bus.publish("chat.line", {"channel": "World", "text": "Welcome to Foundry City"})
	app.event_bus.publish("chat.line", {"channel": "System", "text": "Wilderness routes are open"})
	var view: Vector2 = hud.get_viewport_rect().size
	var bar := HudLayout.bar_rect(view)
	var slot_size := HudLayout.slot_size(view)
	var menu_size := HudLayout.menu_size(view)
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
	var orb_space = Control.new()
	orb_space.custom_minimum_size.x = HudLayout.orb_space(view)
	action_row.add_child(orb_space)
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
	for title in ["CHARACTER", "BAG", "SKILLS", "SOCIAL", "SYSTEM"]:
		var utility = Button.new()
		utility.text = title
		utility.custom_minimum_size = menu_size
		utility.focus_mode = Control.FOCUS_NONE
		utility.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		utility.alignment = HORIZONTAL_ALIGNMENT_CENTER
		utility.add_theme_font_size_override("font_size", 12)
		var rim: Color = appearance.color_for("#ffe19a") if title == "CHARACTER" else Color("#c99342")
		utility.add_theme_stylebox_override("normal", control_style(appearance.color_for("#28576b") if title == "CHARACTER" else Color("#17374a"), rim, 8, 2))
		utility.add_theme_stylebox_override("hover", control_style(appearance.color_for("#28576b"), appearance.color_for("#ffe19a"), 8, 2))
		utility.add_theme_stylebox_override("pressed", control_style(Color("#0a2230"), appearance.color_for("#ffe19a"), 8, 3))
		action_row.add_child(utility)
		if title == "SOCIAL":
			utility.pressed.connect(func(): toggle_social_flyout(hud))
	## The orbs sit inside the left end of the bar.
	var spots := HudLayout.orbs_at(view)
	hp_orb.position = spots[0]
	mp_orb.position = spots[1]
	## A resized window keeps the bar centred on the bottom edge.
	var recentre := func():
		var now: Vector2 = hud.get_viewport_rect().size
		action.position = HudLayout.bar_rect(now).position
		var places := HudLayout.orbs_at(now)
		hp_orb.position = places[0]
		mp_orb.position = places[1]
	hud.resized.connect(recentre)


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


func run_social_option(action: String) -> void:
	if is_instance_valid(social_flyout):
		social_flyout.queue_free()
		social_flyout = null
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
