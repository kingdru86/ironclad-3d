extends SceneTree

## Single Player inside the real app shell: one press starts the on-device world, creates or
## reuses the device account, signs in and lands on character choice, with no sign-in screen.
## Run tools/build_localworld.py first.

const App := preload("res://scripts/bootstrap.gd")
const ScreenIds := preload("res://scripts/screens/screen_ids.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func wait_for_screen(app, wanted, frames := 600) -> bool:
	while frames > 0 and app.screen != wanted:
		await process_frame
		frames -= 1
	return app.screen == wanted


func _init() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://local_world_account.cfg"))
	var app = App.new()
	root.add_child(app)
	await process_frame
	await process_frame
	app.show_title()
	app.start_single_player()
	check(await wait_for_screen(app, ScreenIds.Screen.CHARACTER), "first press: account is created and character choice opens")
	check(app.solo_mode(), "the client is signed in to the on-device world")
	app.show_title()
	app.start_single_player()
	check(await wait_for_screen(app, ScreenIds.Screen.CHARACTER), "second press: the same account signs in again")
	app.start_multiplayer()
	check(app.screen == ScreenIds.Screen.LOGIN and app.remote_auth.api_url != "http://127.0.0.1:18080", "Multiplayer leaves the on-device world behind")
	app.local_world.stop()
	quit(1 if failures > 0 else 0)
