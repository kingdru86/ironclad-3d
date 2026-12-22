extends SceneTree

## MENU > SYSTEM: a box with SETTINGS and module entries (notifications' ALERTS, with the unread
## count); no floating ALERTS or MESSENGER buttons on any screen.

const App := preload("res://scripts/bootstrap.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func names(box: Node) -> Array:
	return box.find_children("*", "Button", true, false).map(func(b): return b.text)


func _init() -> void:
	await process_frame
	var app = App.new()
	root.add_child(app)
	for i in 3:
		await process_frame
	app.selected_class = "Warrior"
	app.show_game()
	await process_frame
	var game = app.game_screens
	game.open_menu_option(game.game_hud, "SYSTEM")
	check(is_instance_valid(game.system_flyout), "SYSTEM opens its box")
	check(names(game.system_flyout) == ["SETTINGS", "ALERTS"], "SETTINGS, then ALERTS from notifications: %s" % str(names(game.system_flyout)))
	game.open_menu_option(game.game_hud, "SOCIAL")
	check(not is_instance_valid(game.system_flyout) and is_instance_valid(game.social_flyout), "SOCIAL replaces the SYSTEM box")
	game.open_menu_option(game.game_hud, "SOCIAL")
	check(not is_instance_valid(game.social_flyout), "SOCIAL again closes its box")
	# Signed in: the list exists, its title carries the unread count, and ALERTS opens it.
	app.remote_auth.session_token = "token"
	var notifications = app.module_manager.modules["notifications"]["provider"]
	notifications.app_tick(0.0, app)
	var bell = notifications._bell
	bell.on_reply({"ok": true, "path": "/v1/notifications/list", "notifications": [], "unread": 3, "muted": []})
	game.open_menu_option(game.game_hud, "SYSTEM")
	var alerts: Array = game.system_flyout.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("ALERTS"))
	check(alerts.size() == 1 and alerts[0].text == "ALERTS (3)", "ALERTS shows the unread count")
	alerts[0].pressed.emit()
	check(bell.panel.visible and not is_instance_valid(game.system_flyout), "ALERTS opens the list and closes the box")
	app.messenger_desktop.unread_total = 2
	game.open_menu_option(game.game_hud, "SOCIAL")
	check("MESSENGER (2)" in names(game.social_flyout), "SOCIAL > MESSENGER shows unread messages")
	var floating: Array = app.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.get_parent().get_parent().is_queued_for_deletion() and (b.text.begins_with("ALERTS") or "MESSENGER" in b.text) and not game.social_flyout.is_ancestor_of(b))
	check(floating.is_empty(), "no floating ALERTS or MESSENGER buttons: %s" % str(floating.map(func(b): return str(b.get_path()))))
	check(app.module_manager.disable("notifications"), "notifications switch off")
	game.close_menu_flyouts()
	game.open_menu_option(game.game_hud, "SYSTEM")
	check(names(game.system_flyout) == ["SETTINGS"], "without them SYSTEM only has SETTINGS")
	game.system_flyout.find_children("*", "Button", true, false)[0].pressed.emit()
	await process_frame
	check(app.screen == app.Screen.HOME and app.ui.find_child("CommunityShell", false, false) != null, "SETTINGS opens the Settings page")
	app.remote_auth.session_token = ""
	app.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
