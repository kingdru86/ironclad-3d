extends SceneTree

## SOCIAL opens a box of options above it; SOCIAL again closes it.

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
	var buttons: Array = app.ui.find_children("*", "Button", true, false)
	var social: Button = buttons.filter(func(b): return b.text == "SOCIAL")[0]
	check(buttons.any(func(b): return b.text == "CHARACTER") and not buttons.any(func(b): return b.text == "SKILL"), "the first menu button is CHARACTER")
	check(app.game_screens.social_flyout == null, "the pop-up starts closed")
	social.pressed.emit()
	await process_frame
	var fly = app.game_screens.social_flyout
	check(fly != null and is_instance_valid(fly), "SOCIAL opens the pop-up")
	var names: Array = fly.find_children("*", "Button", true, false).map(func(b): return b.text)
	check(names == ["PROFILE", "MESSENGER", "FRIENDS", "GUILD"], "the box lists Profile, Messenger, Friends and Guild: %s" % str(names))
	social.pressed.emit()
	await process_frame
	check(app.game_screens.social_flyout == null or not is_instance_valid(app.game_screens.social_flyout), "SOCIAL again closes it")

	# The character sheet.
	var character: Button = app.ui.find_children("*", "Button", true, false).filter(func(b): return b.text == "CHARACTER")[0]
	character.pressed.emit()
	await process_frame
	var sheet = app.game_screens.character_panel
	check(sheet != null and is_instance_valid(sheet), "CHARACTER opens the character sheet")
	var sheet_buttons: Array = sheet.find_children("*", "Button", true, false)
	check(sheet_buttons.any(func(b): return b.text == "CLOSE" and b.custom_minimum_size.y >= 56) and sheet_buttons.any(func(b): return b.text == "✕"), "it has big CLOSE and ✕ buttons")
	check(app.game_screens.character_stats.text.contains("Life"), "it shows the life and energy lines")
	app.event_bus.publish("combat.snapshot", {"me": {"lvl": 2, "hp": 150, "max": 270, "en": 40, "enmax": 100}, "target": {}})
	check(app.game_screens.character_stats.text.contains("150 / 270") and app.game_screens.character_stats.text.contains("Level 2"), "the numbers follow the combat snapshot")
	var game = app.game_screens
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
	var bag_button: Button = app.ui.find_children("*", "Button", true, false).filter(func(b): return b.text == "BAG")[0]
	bag_button.pressed.emit()
	await process_frame
	var bag = app.game_screens.bag_panel
	check(bag != null and is_instance_valid(bag), "BAG opens the bag")
	var grid: GridContainer = bag.find_children("*", "GridContainer", true, false)[0]
	check(grid.get_child_count() == 30 and grid.columns == 6, "the bag is a grid of 30 slots in 6 columns")
	check(bag.find_children("*", "Button", true, false).any(func(b): return b.text == "CLOSE" and b.custom_minimum_size.y >= 56), "it has a big CLOSE button")
	bag_button.pressed.emit()
	await process_frame
	check(app.game_screens.bag_panel == null, "BAG again closes it")
	bag_button.pressed.emit()
	await process_frame
	social.pressed.emit()
	await process_frame
	check(app.game_screens.bag_panel == null and is_instance_valid(app.game_screens.social_flyout), "opening SOCIAL closes the bag")
	social.pressed.emit()
	await process_frame
	character.pressed.emit()
	await process_frame
	character.pressed.emit()
	await process_frame
	social.pressed.emit()
	await process_frame
	check(app.game_screens.character_panel == null and is_instance_valid(app.game_screens.social_flyout), "opening SOCIAL closes the character sheet")
	quit(1 if failures > 0 else 0)
