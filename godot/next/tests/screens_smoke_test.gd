extends SceneTree

## Every screen of the app shell builds without errors and leaves something on screen,
## and the shell's public screen API still reaches the screen scripts.

var failures := 0


func _initialize() -> void:
	call_deferred("verify")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func verify() -> void:
	var app = load("res://scripts/bootstrap.gd").new()
	root.add_child(app)
	await process_frame
	var screens := {
		"title": app.show_title,
		"login": app.show_login,
		"register": app.show_register,
		"reset password": app.show_reset_password,
		"recovery codes": func() -> void: app.show_recovery_codes(["AAAA-BBBB-CCCC-DDDD"]),
		"home": app.show_home,
		"security": app.show_security,
		"profile": app.show_profile,
		"friends": app.show_friends,
		"messages": app.show_messages,
		"settings": app.show_settings,
		"game selection": app.show_game_selection,
		"server": app.show_server,
		"character": app.show_character,
		"game": app.show_game,
	}
	for name in screens:
		var before: int = app.screen
		screens[name].call()
		await process_frame
		check(app.ui.get_child_count() > 0, "%s screen draws something" % name)
	app.show_game()
	check(app.screen == app.Screen.GAME, "game screen sets the screen id")
	app.show_login()
	check(app.screen == app.Screen.LOGIN, "login screen sets the screen id")
	check(app.ui_kit != null and app.auth_screens != null and app.social_screens != null and app.game_screens != null and app.world_builder != null, "screen scripts exist")
	check(app.world_root.get_child_count() > 20, "the 3D city is built")
	app.queue_free()
	print("Screens smoke: %d failures" % failures)
	quit(1 if failures > 0 else 0)
