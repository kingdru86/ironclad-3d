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
	quit(1 if failures > 0 else 0)
