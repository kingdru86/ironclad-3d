extends SceneTree

## The top-left player plate shows level, Power, name, class and effects from the published events,
## opens the character sheet from the portrait, and leaves nothing behind when switched off.

const App := preload("res://scripts/bootstrap.gd")
const Model := preload("res://modules/player-plate/plate_model.gd")
const CombatHud := preload("res://modules/combat-hud/hud_model.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func plates(app) -> Array:
	return app.ui.find_children("PlayerPlate", "Control", true, false).filter(func(n): return not n.is_queued_for_deletion())


func _init() -> void:
	# Rules.
	for view: Vector2 in [Vector2(1280, 720), Vector2(2340, 1080), Vector2(960, 540)]:
		var spots := Model.layout(view)
		var plate: Rect2 = spots["plate"]
		var target_left: float = CombatHud.layout(view)["target"].x
		check(spots["portrait"].position.x >= 0.0 and plate.end.x < target_left, "at %s the plate stays left of the target frame" % str(view))
	check(Model.name_text("  ") == "Survivor" and Model.name_text("x".repeat(30)).length() == Model.NAME_LIMIT, "names have a default and a limit")
	check(Model.effect_count({"burning": 3.0, "chilled": 0.0}) == 1 and Model.effect_count(null) == 0, "only running effects count")
	check(Model.power_text(-5) == "Power  0", "Power is never negative")
	# In the game.
	await process_frame
	var app = App.new()
	root.add_child(app)
	for i in 4:
		await process_frame
	check(app.module_manager.get_state("player-plate") == "enabled", "the plate module is enabled")
	var plate_module = app.module_manager.modules["player-plate"]["provider"]
	app.characters.select_character({"name": "Kingdru", "class": "Paladin", "level": 1, "world": "eternal"})
	app.selected_class = "Paladin"
	app.show_game()
	await process_frame
	plate_module.app_tick(0.0, app)
	check(plates(app).size() == 1, "the plate is on the HUD")
	app.event_bus.publish("combat.snapshot", {"me": {"lvl": 7, "st": {"burning": 3.0}}, "target": {}})
	app.event_bus.publish("items.worn", {"slots": {}, "bp": 42})
	plate_module.app_tick(0.0, app)
	var texts: Array = plates(app)[0].find_children("*", "Label", true, false).map(func(l): return l.text)
	check("Kingdru" in texts and "Paladin" in texts and "7" in texts and "Power  42" in texts and "Effects x1" in texts,
		"it shows name, class, level 7, Power 42 and one effect: %s" % str(texts))
	var portrait: Control = plates(app)[0].find_child("Portrait", true, false)
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	portrait.gui_input.emit(click)
	check(is_instance_valid(app.game_screens.character_panel), "tapping the portrait opens the character sheet")
	plate_module.app_tick(0.0, app)
	check(plates(app).size() == 1, "ticking again adds no second plate")
	check(app.module_manager.disable("player-plate"), "the plate switches off")
	await process_frame
	check(plates(app).is_empty(), "switched off, the top-left corner is empty")
	check(app.module_manager.enable("player-plate"), "the plate switches back on")
	plate_module.app_tick(0.0, app)
	check(plates(app).size() == 1, "switched on again, the plate is back")
	quit(1 if failures > 0 else 0)
