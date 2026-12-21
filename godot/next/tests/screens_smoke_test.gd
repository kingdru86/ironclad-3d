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
	# The server-backed chat: list view, then an open chat that redraws without rebuilding the page.
	app.remote_auth.session_token = "test-token"
	app.module_manager.enable("messenger")
	app.social.conversations = [{"peer": {"username": "Mara"}, "last": {"body": "hi"}, "unread": 2}]
	app.show_messages()
	await process_frame
	check(app.ui.get_child_count() > 0 and app.chat_peer == "", "chat list draws")
	app.show_messages("Mara")
	await process_frame
	check(app.chat_peer == "Mara", "chat opens for the chosen friend")
	var compose_count: int = app.content.get_child_count()
	app.social.thread = {"peer": {"username": "Mara"}, "messages": [{"id": 1, "mine": false, "body": "hello", "deleted": false}, {"id": 2, "mine": true, "body": "", "deleted": true}]}
	app.show_chat_again()
	check(app.content.get_child_count() == compose_count, "a refresh keeps the compose box")
	check(app.chat_list.get_child_count() >= 3, "messages are drawn")
	app.show_home()
	check(app.chat_peer == "", "leaving the chat clears it")
	app.remote_auth.session_token = ""
	app.show_game()
	check(app.screen == app.Screen.GAME, "game screen sets the screen id")
	app.show_login()
	check(app.screen == app.Screen.LOGIN, "login screen sets the screen id")
	await process_frame
	var placeholders := func(): return app.content.find_children("*", "LineEdit", true, false).map(func(f): return f.placeholder_text)
	check(placeholders.call() == ["Username", "Password"], "sign-in asks only for username and password: %s" % str(placeholders.call()))
	for button in app.content.find_children("*", "Button", true, false):
		if button.text == "REGISTER":
			button.pressed.emit()
			break
	await process_frame
	check(placeholders.call().size() == 3 and not placeholders.call().any(func(p): return "server" in p.to_lower() or "url" in p.to_lower()), "registering asks for no server address: %s" % str(placeholders.call()))
	check(app.ui_kit != null and app.auth_screens != null and app.social_screens != null and app.game_screens != null and app.world_builder != null, "screen scripts exist")
	check(app.world_root.get_child_count() > 20, "the 3D city is built")
	app.queue_free()
	print("Screens smoke: %d failures" % failures)
	quit(1 if failures > 0 else 0)
