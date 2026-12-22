extends SceneTree

## The screens before the game take the in-game iron look (title, sign-in, character choice),
## while the community pages keep their own approved look.

const App := preload("res://scripts/bootstrap.gd")
const GameStyle := preload("res://scripts/screens/game_style.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func button_named(app, text: String) -> Button:
	var found: Array = app.ui.find_children("*", "Button", true, false).filter(func(b): return b.text == text)
	return found[0] if not found.is_empty() else null


func _init() -> void:
	await process_frame
	var app = App.new()
	root.add_child(app)
	for i in 4:
		await process_frame
	app.show_title()
	await process_frame
	await process_frame
	check(app.ui.find_child("Backdrop", false, false) != null and app.ui.find_child("TitleShade", false, false) != null, "the title darkens the world behind it")
	check(app.ui.find_child("Wordmark", true, false) != null or app.game_style.logo() != null, "the title is lettered when there is no logo art")
	check(app.ui.find_child("Scene", false, false) is TextureRect, "a still picture fills the screen behind the title")
	check(app.get_viewport().disable_3d, "the live world is not drawn behind the title")
	var multiplayer_button := button_named(app, "MULTIPLAYER")
	check(multiplayer_button != null and multiplayer_button.get_theme_stylebox("normal") is StyleBoxTexture, "title buttons sit on the iron plate")
	app.start_multiplayer()
	await process_frame
	await process_frame
	var fields: Array = app.ui.find_children("*", "LineEdit", true, false)
	var well: StyleBox = fields[0].get_theme_stylebox("normal") if not fields.is_empty() else null
	check(well is StyleBoxFlat and well.border_color == GameStyle.EDGE, "sign-in fields are iron wells with a bronze underline")
	var register := button_named(app, "REGISTER")
	check(register != null and register.get_theme_stylebox("normal") is StyleBoxEmpty, "REGISTER is a text link")
	check(app.ui.find_children("*", "Button", true, false).filter(func(b): return b.text == "SIGN IN")[0].custom_minimum_size.x >= 320.0, "menu buttons keep one plate width")
	app.module_manager.disable("hud-frames")
	app.show_title()
	await process_frame
	await process_frame
	check(button_named(app, "MULTIPLAYER").get_theme_stylebox("normal") is StyleBoxFlat, "without the theme the title uses the plain iron look")
	app.module_manager.enable("hud-frames")
	app.screen = app.Screen.HOME
	app.clear_ui()
	app.add_title("Community", 24, Color.WHITE)
	await process_frame
	await process_frame
	check(app.get_viewport().disable_3d, "community pages cover the world, so it is not drawn behind them")
	app.show_home()
	await process_frame
	await process_frame
	var shell: Node = app.ui.find_child("CommunityShell", false, false)
	check(shell != null and shell.find_child("ThemeHeader", true, false) == null, "the dashboard has no zodiac banner")
	check(shell != null and shell.find_child("TopBar", true, false) != null, "the dashboard has the iron top bar")
	check(app.ui.find_child("Backdrop", false, false) == null, "the dashboard draws its own backdrop, not a second one")
	app.screen = app.Screen.GAME
	app.clear_ui()
	await process_frame
	await process_frame
	check(not app.get_viewport().disable_3d, "entering the game draws the world again")
	quit(1 if failures > 0 else 0)
