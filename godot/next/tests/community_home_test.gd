extends SceneTree

## The community Home in the game's look: framed windows, a close button that returns to the game
## (or to character select before playing), the game always under My Games, friends online
## first, and the milestone sharing toggle.

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func _initialize() -> void:
	call_deferred("verify")


func verify() -> void:
	var app = load("res://scripts/bootstrap.gd").new()
	root.add_child(app)
	await process_frame
	var opened: Array = []
	app.social.friends = ["zed", "amy", "bob"]
	app.social.presence = {"amy": {"state": "offline", "game": ""}, "bob": {"state": "online", "game": ""}, "zed": {"state": "in_game", "game": "Ironclad"}}
	app.show_home()
	await process_frame
	await process_frame
	var shell: Node = app.ui.find_child("CommunityShell", false, false)
	check(shell != null, "the community opens")
	for panel_name in ["TopBar", "ActivityPanel", "FriendsRail"]:
		var panel: Control = shell.find_child(panel_name, true, false)
		check(panel != null and panel.get_theme_stylebox("panel").get_script() == preload("res://scripts/screens/iron_frame.gd"), "%s has the window frame" % panel_name)
	var rows: Array = shell.find_children("Friend_*", "HBoxContainer", true, false).map(func(r): return str(r.name))
	check(rows == ["Friend_zed", "Friend_bob", "Friend_amy"], "friends in game and online come first: %s" % str(rows))
	check(shell.find_child("FriendsTitle", true, false).text == "FRIENDS  2 / 3 online", "the friends heading counts who is online")
	check(shell.find_child("GameTile", true, false) == null and shell.find_children("*", "Button", true, false).all(func(b): return not b.text in ["My Games", "Collections", "Browse games"]), "no games list, My Games or Collections")
	check(shell.find_child("ShareMilestones", true, false) != null, "Home offers sharing game milestones")
	# Closing before playing goes to character select.
	shell.find_child("CloseCommunity", true, false).pressed.emit()
	await process_frame
	check(app.screen == app.Screen.CHARACTER, "closing before playing goes to character select")
	# While a character is in play, close and My Games both return to the game.
	app.selected_class = "Warrior"
	app.selected_character = "Hero"
	app.show_home()
	await process_frame
	shell = app.ui.find_child("CommunityShell", false, false)
	check(shell.find_child("ReturnToGame", true, false) != null, "RETURN TO GAME shows while playing")
	shell.find_child("CloseCommunity", true, false).pressed.emit()
	await process_frame
	check(app.screen == app.Screen.GAME, "closing while playing returns to the game")
	app.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
