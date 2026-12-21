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
	check(not plain_bar is StyleBoxTexture and frames_on(app.hotbar_slots[0]) == 0, "switched off, the HUD is plain")
	app.module_manager.enable("hud-frames")
	theme.app_tick(0.0, app)
	check(bar.get_theme_stylebox("panel") is StyleBoxTexture, "the hotbar sits on the skull plate")
	check(app.hotbar_slots.all(func(s): return frames_on(s) == 1), "every slot has one iron frame")
	check(orbs.size() == 2 and orbs.all(func(o): return frames_on(o) == 1), "both orbs have a ring")
	check(menu.get_theme_stylebox("normal") is StyleBoxTexture, "MENU sits on a plate")
	var ring: TextureRect = orbs[0].get_children().filter(func(c): return c.name == "hud_frames")[0]
	check(ring.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the frames let taps through")
	theme.app_tick(0.0, app)
	check(app.hotbar_slots.all(func(s): return frames_on(s) == 1), "ticking again adds nothing")
	check(app.module_manager.disable("hud-frames"), "the theme switches off")
	await process_frame
	await process_frame
	check(bar.get_theme_stylebox("panel") == plain_bar, "switching off restores the bar style")
	check(app.hotbar_slots[0].get_theme_stylebox("normal") == plain_slot, "switching off restores the slot style")
	check(menu.get_theme_stylebox("normal") == plain_menu, "switching off restores the MENU style")
	check(app.hotbar_slots.all(func(s): return frames_on(s) == 0) and orbs.all(func(o): return frames_on(o) == 0), "switching off removes every frame")
	check(app.module_manager.enable("hud-frames"), "the theme switches back on")
	app.show_game()
	await process_frame
	theme.app_tick(0.0, app)
	check(frames_on(app.hotbar_slots[0]) == 1, "a rebuilt HUD is dressed again")
	quit(1 if failures > 0 else 0)
