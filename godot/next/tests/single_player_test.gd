extends SceneTree

## Single Player inside the real app shell: one press starts the on-device world, creates or
## reuses the device account, signs in and lands on character select, with no sign-in screen. A
## new account goes straight to creating a character; creating or picking one plays it at once.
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


## Waits up to `seconds` for a screen. By time, not frames: the first press starts the on-device
## server and creates an account, which takes a few seconds however fast frames run headless.
func wait_for_screen(app, wanted, seconds := 20.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline and app.screen != wanted:
		await process_frame
	return app.screen == wanted


func wait_until(test: Callable, seconds := 20.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline and not test.call():
		await process_frame
	return test.call()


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
	var solo_server = app.local_world._server
	check(solo_server.ctx.admin.permissions.level_of(solo_server.ctx.admin.accounts[LocalWorld.ACCOUNT_NAME]) == 40, "the device's own player is Administrator of their private world")
	check("items.manage" in app.auth.account.get("permissions", []), "the signed-in account already carries Administrator rights")
	var stored := str(solo_server.ctx.store.accounts[LocalWorld.ACCOUNT_NAME].get("password", ""))
	check(stored.begins_with("pbkdf2-sha256$1000$") and solo_server.ctx.passwords.rounds == 1000, "the device-only world uses light password work")
	var screens = app.character_screens
	check(await wait_until(func(): return is_instance_valid(screens.create_button) and screens.create_button.is_inside_tree()), "a new account goes straight to creating a character")
	check(screens.pages.map(func(p: Dictionary) -> String: return p["title"]) == ["CLASS & VERSION", "BODY & SKIN", "HAIR", "NAME"], "creation is four pages: class, body and skin, hair, then the name")
	check(screens.page == 0 and screens.pages[0]["node"].visible and not screens.pages[3]["node"].visible and screens.next_button.visible and not screens.create_button.visible, "it opens on the first page with NEXT and no CREATE yet")
	check(screens.page_title.text.begins_with("STEP 1 OF 4") and app.ui.find_child("LookPicker", true, false) != null, "the step shows, with the character preview")
	for i in 3:
		screens.next_button.pressed.emit()
	check(screens.page == 3 and screens.pages[3]["node"].visible and not screens.pages[0]["node"].visible and screens.create_button.visible and not screens.next_button.visible, "NEXT walks to the name page, where CREATE AND PLAY takes NEXT's place")
	screens.back_button.pressed.emit()
	check(screens.page == 2 and screens.back_button.text == "BACK", "BACK goes a page back")
	screens._turn(0)
	check(screens.back_button.text == "MENU", "and on the first page leaves creation")
	screens.name_field.text = "Hero"
	screens.picked_class = "Sorcerer"
	check(app.ui.find_children("World_*", "Button", true, false).size() == 3, "creation offers Eternal, Seasonal and Blitz")
	screens.picked_world = "Blitz"
	screens.create()
	check(await wait_for_screen(app, ScreenIds.Screen.GAME), "creating a character plays it at once")
	check(app.selected_character == "Hero" and app.selected_class == "Sorcerer" and app.characters.active_character["name"] == "Hero", "the game runs as the new Sorcerer, Hero")
	check(app.selected_server == "Blitz" and app.characters.active_character["world"] == "Blitz", "Hero plays the version it was made for")
	app.show_title()
	app.start_single_player()
	check(await wait_for_screen(app, ScreenIds.Screen.CHARACTER), "second press: the same account signs in again")
	await wait_until(func(): return not app.ui.find_children("Character_Hero", "Button", true, false).is_empty())
	var slot: Array = app.ui.find_children("Character_Hero", "Button", true, false)
	check(slot.size() == 1 and screens.roster.size() == 1, "character select lists Hero")
	check(slot.size() == 1 and slot[0].text.ends_with("Blitz"), "Hero's card shows its version")
	if slot.size() == 1:
		slot[0].pressed.emit()
	check(app.screen == ScreenIds.Screen.GAME and app.selected_character == "Hero", "picking a character plays it at once")
	await wait_until(func(): return str(app.local_world._server.ctx.store.accounts[LocalWorld.ACCOUNT_NAME].get("display_name", "")) == "Hero")
	check(str(app.auth.account.get("display_name", "")) == "Hero" and str(app.local_world._server.ctx.store.accounts[LocalWorld.ACCOUNT_NAME].get("display_name", "")) == "Hero", "the profile shows the character being played, not the hidden account")
	var looks_of = app.module_manager.provider_of("appearance")
	if looks_of != null:
		app.event_bus.publish("appearance.dress", {"key": "showcase", "look": {}, "like": "local"})
		check(looks_of.looks.has("showcase"), "the showcase figure is dressed as your character")
	# Deleting: the name must be typed, then the account has no characters and create opens.
	app.show_character()
	await wait_until(func(): return not app.ui.find_children("Delete_Hero", "Button", true, false).is_empty())
	app.ui.find_children("Delete_Hero", "Button", true, false)[0].pressed.emit()
	check(screens.delete_button.disabled, "delete waits for the name to be typed")
	screens.confirm_field.text = "Hero"
	screens.confirm_field.text_changed.emit("Hero")
	check(not screens.delete_button.disabled, "typing the name enables delete")
	screens.delete_button.pressed.emit()
	check(await wait_until(func(): return is_instance_valid(screens.create_button) and screens.create_button.is_inside_tree()), "with its only character deleted, the account goes back to creating one")
	check(screens.roster.is_empty(), "Hero is gone")
	app.show_settings()
	check(not app.ui.find_children("*", "Button", true, false).filter(func(b): return b.text == "ADMIN PANEL").is_empty(), "Settings offers the ADMIN PANEL in Single Player")
	app.start_multiplayer()
	check(app.screen == ScreenIds.Screen.LOGIN and app.remote_auth.api_url != "http://127.0.0.1:18080", "Multiplayer leaves the on-device world behind")
	app.local_world.stop()
	quit(1 if failures > 0 else 0)
