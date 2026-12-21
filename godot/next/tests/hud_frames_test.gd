extends SceneTree

## The gothic HUD theme dresses the hotbar, slots, orbs and MENU, and switching it off restores
## the plain HUD exactly.

const App := preload("res://scripts/bootstrap.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func frames_on(node: Node) -> int:
	return node.get_children().filter(func(c): return c.name == "hud_frames" and not c.is_queued_for_deletion()).size()


func _init() -> void:
	await process_frame
	var app = App.new()
	root.add_child(app)
	for i in 4:
		await process_frame
	check(app.module_manager.get_state("hud-frames") == "enabled", "the theme is enabled")
	var theme = app.module_manager.modules["hud-frames"]["provider"]
	app.module_manager.disable("hud-frames")
	app.show_game()
	await process_frame
	await process_frame
	var bar: Control = app.hotbar_slots[0].get_parent().get_parent()
	var plain_bar: StyleBox = bar.get_theme_stylebox("panel")
	var plain_slot: StyleBox = app.hotbar_slots[0].get_theme_stylebox("normal")
	var menu: Button = app.ui.find_children("*", "Button", true, false).filter(func(b): return b.text == "MENU")[0]
	var plain_menu: StyleBox = menu.get_theme_stylebox("normal")
	var orbs: Array = app.ui.find_children("*", "Control", true, false).filter(func(n): return n.get("title") in ["HP", "MP"] and n.has_method("set_diameter"))
	check(frames_on(app.hotbar_slots[0].get_parent().get_parent()) == 0, "switched off, the HUD is plain")
	app.module_manager.enable("hud-frames")
	theme.app_tick(0.0, app)
	await process_frame
	check(frames_on(bar) == 1, "the hotbar has the iron frame")
	var holder: Control = bar.get_children().filter(func(c): return c.name == "hud_frames")[0]
	var frame: TextureRect = holder.get_child(0)
	var scale: float = frame.size.x / 2048.0
	for index in [0, 9]:
		var slot: Control = app.hotbar_slots[index]
		var opening := holder.position + frame.position + Vector2(169.0 + 190.0 * index, 127.5) * scale
		var centre: Vector2 = slot.get_parent().position + slot.position + slot.size * 0.5
		check(opening.distance_to(centre) <= 1.5, "opening %d sits on slot %d (off by %.1f px)" % [index + 1, index + 1, opening.distance_to(centre)])
	check(absf(172.0 * scale - app.hotbar_slots[0].size.x) <= 3.0, "an opening is the size of a slot")
	check(orbs.size() == 2 and orbs.all(func(o): return frames_on(o) == 1), "both orbs have a ring")
	check(menu.get_theme_stylebox("normal") is StyleBoxTexture, "MENU sits on a plate")
	check(app.game_style.box("button") is StyleBoxTexture and app.game_style.box("button_hover") is StyleBoxTexture, "in-game buttons get the iron plate through the game.style slot")
	check(app.game_style.box("button_small") is StyleBoxFlat and app.game_style.box("panel") is StyleBoxFlat, "small buttons and panels keep the plain iron look without their own art")
	var ring: TextureRect = orbs[0].get_children().filter(func(c): return c.name == "hud_frames")[0]
	check(ring.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the frames let taps through")
	theme.app_tick(0.0, app)
	check(frames_on(bar) == 1, "ticking again adds nothing")
	check(app.module_manager.disable("hud-frames"), "the theme switches off")
	await process_frame
	await process_frame
	check(bar.get_theme_stylebox("panel") == plain_bar, "switching off restores the bar style")
	check(app.hotbar_slots[0].get_theme_stylebox("normal") == plain_slot, "switching off restores the slot style")
	check(menu.get_theme_stylebox("normal") == plain_menu, "switching off restores the MENU style")
	check(frames_on(bar) == 0 and orbs.all(func(o): return frames_on(o) == 0), "switching off removes every frame")
	check(app.game_style.box("button") is StyleBoxFlat, "switched off, buttons fall back to the plain iron look")
	check(app.module_manager.enable("hud-frames"), "the theme switches back on")
	app.show_game()
	await process_frame
	theme.app_tick(0.0, app)
	check(frames_on(app.hotbar_slots[0].get_parent().get_parent()) == 1, "a rebuilt HUD is dressed again")
	quit(1 if failures > 0 else 0)
