extends SceneTree

## The title screen offers Single Player (not available yet), Multiplayer and Settings, and
## the Settings screen has an update check that works before signing in.

const App := preload("res://scripts/bootstrap.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func texts(node: Node) -> Array:
	var found: Array = []
	for child in node.get_children():
		if child is Button:
			found.append(child.text)
		found.append_array(texts(child))
	return found


func _init() -> void:
	var app = App.new()
	root.add_child(app)
	await process_frame
	await process_frame
	app.show_title()
	var buttons := texts(app.ui)
	check(buttons.any(func(t): return t.begins_with("SINGLE PLAYER")), "title lists Single Player (enabled only when the local server is packed in)")
	check("MULTIPLAYER" in buttons and "SETTINGS" in buttons and "QUIT" in buttons, "title lists Multiplayer, Settings and Quit")
	check(not ("LOGIN" in buttons), "the old LOGIN button is now Multiplayer")
	app.show_title_settings()
	buttons = texts(app.ui)
	check("CHECK FOR UPDATES" in buttons and "BACK" in buttons, "settings has an update check and a back button")
	quit(1 if failures > 0 else 0)
