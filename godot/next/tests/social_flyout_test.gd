extends SceneTree

## MENU (or Esc) opens the menu; its rows open the character sheet, the bag and the SOCIAL options.

const App := preload("res://scripts/bootstrap.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func _init() -> void:
	await process_frame
	var app = App.new()
	root.add_child(app)
	for i in 4:
		await process_frame
	app.show_game()
	await process_frame
	var game = app.game_screens
	var buttons: Array = app.ui.find_children("*", "Button", true, false)
	check(not buttons.any(func(b): return b.text in ["CHARACTER", "BAG", "SOCIAL"]), "no menu buttons sit on the hotbar")
	var menu: Button = buttons.filter(func(b): return b.text == "MENU")[0]
	check(menu.size.y >= 56, "the MENU button is big enough to tap")
	menu.pressed.emit()
	await process_frame
	check(is_instance_valid(game.menu_panel), "MENU opens the menu")
	var rows: Array = game.menu_panel.find_children("*", "Button", true, false).map(func(b): return b.text)
	check(rows.slice(0, 5) == ["CHARACTER", "BAG", "SKILLS", "SOCIAL", "SYSTEM"], "the menu lists Character, Bag, Skills, Social, System first: %s" % str(rows))
	check(rows.size() - 5 == game.app.module_manager.ui_slots("hud.menu.").size(), "then one entry per module that adds one: %s" % str(rows))
	menu.pressed.emit()
	await process_frame
	check(game.menu_panel == null, "MENU again closes it")
	game.on_escape()
	await process_frame
	check(is_instance_valid(game.menu_panel), "Esc opens the menu")
	game.on_escape()
	await process_frame
	check(game.menu_panel == null, "Esc again closes it")
	check(app.game_screens.social_flyout == null, "the pop-up starts closed")
	var social: Callable = func(): row(game, "SOCIAL")
	var character: Callable = func(): row(game, "CHARACTER")
	var bag_button: Callable = func(): row(game, "BAG")
	social.call()
	await process_frame
	var fly = app.game_screens.social_flyout
	check(fly != null and is_instance_valid(fly), "SOCIAL opens the pop-up")
	var names: Array = fly.find_children("*", "Button", true, false).map(func(b): return b.text)
	check(names.slice(0, 3) == ["PROFILE", "MESSENGER", "FRIENDS"], "the box lists Profile, Messenger and Friends first: %s" % str(names))
	check(names.size() - 3 == game.app.module_manager.ui_slots("hud.social.").size(), "then one entry per module that adds one: %s" % str(names))
	check(("GUILD" in names) == game.app.module_manager.has_ui("hud.social.guild"), "GUILD comes from the guild module")
	social.call()
	await process_frame
	check(app.game_screens.social_flyout == null or not is_instance_valid(app.game_screens.social_flyout), "SOCIAL again closes it")
	game.on_escape()
	await process_frame
	check(not game.any_panel_open(), "Esc closes the open menu")

	# The character sheet.
	character.call()
	await process_frame
	var sheet = app.game_screens.character_panel
	check(sheet != null and is_instance_valid(sheet), "CHARACTER opens the character sheet")
	var sheet_buttons: Array = sheet.find_children("*", "Button", true, false)
	check(sheet_buttons.any(func(b): return b.text == "CLOSE" and b.custom_minimum_size.y >= 56) and sheet_buttons.any(func(b): return b.text == "✕"), "it has big CLOSE and ✕ buttons")
	check(app.game_screens.character_stats.text.contains("Life"), "it shows the life and energy lines")
	app.event_bus.publish("combat.snapshot", {"me": {"lvl": 2, "hp": 150, "max": 270, "en": 40, "enmax": 100}, "target": {}})
	check(app.game_screens.character_stats.text.contains("150 / 270") and app.game_screens.character_stats.text.contains("Level 2"), "the numbers follow the combat snapshot")
	check(game.character_tab_buttons.size() == 4 and game.character_tab_buttons.all(func(b): return b.custom_minimum_size.x >= 56), "the sheet has four big tabs: character, equipment, weapon skills, class skills")
	var plus: Array = sheet.find_children("*", "Button", true, false).filter(func(b): return b.text == "+")
	check(plus.size() == 4 and plus.all(func(b): return b.disabled), "four + buttons, all off without points")
	var published: Array = []
	app.event_bus.published.connect(func(t, p): if t in ["combat.allocate", "combat.rebirth"]: published.append([t, p]))
	app.event_bus.publish("combat.sheet", {"class": "warrior", "level": 120, "points": 10, "rebirths": 0, "rebirth_level": 120, "attributes": {"strength": 18, "dexterity": 10, "intelligence": 10, "willpower": 14}, "stats": {}})
	await process_frame
	await process_frame
	plus = game.character_panel.find_children("*", "Button", true, false).filter(func(b): return b.text == "+")
	check(plus.size() == 4 and plus.all(func(b): return not b.disabled), "points switch the + buttons on")
	plus[0].pressed.emit()
	check(published == [["combat.allocate", {"attribute": "strength"}]], "+ asks to raise Strength")
	var rebirth_buttons: Array = game.character_panel.find_children("*", "Button", true, false).filter(func(b): return b.text == "REBIRTH")
	check(rebirth_buttons.size() == 1, "REBIRTH shows once the level allows it")
	rebirth_buttons[0].pressed.emit()
	check(published.back()[0] == "combat.rebirth", "REBIRTH asks for a rebirth")
	for index in [1, 2, 3, 0]:
		game.character_tab_buttons[index].pressed.emit()
		await process_frame
		check(game.character_tab == index and game.character_body.get_child_count() > 0, "tab %d opens" % index)
	sheet_buttons = game.character_panel.find_children("*", "Button", true, false)
	sheet_buttons.filter(func(b): return b.text == "DETAILS")[0].pressed.emit()
	await process_frame
	check(is_instance_valid(app.game_screens.details_panel), "DETAILS opens the stats box")
	app.event_bus.publish("combat.sheet", {"class": "warrior", "level": 2, "attributes": {"strength": 9}, "stats": {"life": 270, "crit": 0.05}})
	await process_frame
	check(app.game_screens.details_rows.get_children().filter(func(c): return not c.is_queued_for_deletion()).size() >= 6, "the stats box fills in when the sheet arrives")
	sheet_buttons = game.character_panel.find_children("*", "Button", true, false)
	sheet_buttons.filter(func(b): return b.text == "CLOSE")[0].pressed.emit()
	await process_frame
	check(app.game_screens.character_panel == null and app.game_screens.details_panel == null, "CLOSE closes the sheet and its details box")

	# The bag.
	bag_button.call()
	await process_frame
	var bag = app.game_screens.bag_panel
	check(bag != null and is_instance_valid(bag), "BAG opens the bag")
	var grid: GridContainer = bag.find_children("*", "GridContainer", true, false)[0]
	check(grid.get_child_count() == 30 and grid.columns == 6, "the bag is a grid of 30 slots in 6 columns")
	check(bag.find_children("*", "Button", true, false).any(func(b): return b.text == "CLOSE" and b.custom_minimum_size.y >= 56), "it has a big CLOSE button")
	bag.find_children("*", "Button", true, false).filter(func(b): return b.text == "CLOSE")[0].pressed.emit()
	await process_frame
	check(app.game_screens.bag_panel == null, "CLOSE closes the bag")
	bag_button.call()
	await process_frame
	check(is_instance_valid(game.bag_panel) and game.menu_panel == null, "BAG opens the bag and closes the menu")
	game.on_escape()
	await process_frame
	check(game.bag_panel == null and game.menu_panel == null, "Esc closes the bag instead of opening the menu")
	character.call()
	await process_frame
	social.call()
	await process_frame
	check(is_instance_valid(game.character_panel) and is_instance_valid(game.social_flyout), "the SOCIAL options open beside the menu while the sheet stays on the left")
	quit(1 if failures > 0 else 0)


## Presses a row of the menu, opening the menu first if needed.
func row(game, title: String) -> void:
	if not is_instance_valid(game.menu_panel):
		game.toggle_menu_panel(game.game_hud)
	for button in game.menu_panel.find_children("*", "Button", true, false):
		if button.text == title:
			button.pressed.emit()
			return
	failures += 1
	print("FAIL: no menu row ", title)
