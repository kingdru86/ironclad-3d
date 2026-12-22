extends SceneTree

## The identity client: the left-panel card, the profile section (title and privacy on your own,
## the card on others'), and the showcase window whose 3D preview exists only while it is open.
## Runs against a stand-in for the server connection.

const App := preload("res://scripts/bootstrap.gd")

var failures := 0


class FakeTransport:
	extends RefCounted
	signal completed(result: Dictionary)
	var session_token := "token"
	var calls: Array = []

	func call_module(path: String, body: Dictionary = {}, _method := 2) -> void:
		calls.append([path, body])

	func request_json(path: String, body: Dictionary = {}, _authorized := true, _method := 2) -> void:
		calls.append([path, body])


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func texts(node: Node) -> String:
	return " | ".join(node.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()).map(func(l): return l.text))


func own_view() -> Dictionary:
	return {"ok": true, "path": "/v1/identity/view", "owner": {"username": "ann", "user_id": "100-0001"},
		"title": "the Veteran", "badges": [{"id": "level_10", "name": "Level 10", "title": "the Initiate", "earned": 1},
		{"id": "level_50", "name": "Level 50", "title": "the Veteran", "earned": 2}, {"id": "guild_joined", "name": "Guild Member", "title": "", "earned": 3}],
		"character": {"name": "Aria", "class": "Archer", "world": "Seasonal", "level": 52, "rebirths": 1},
		"guild": {"name": "Iron Wolves", "rank": "officer"}, "playing": {"game": "Ironclad: New World", "character": "Aria", "since": 1},
		"worn": [{"slot": "weapon", "name": "Azure Sword", "rarity": "rare", "color": "#66b6ff", "kind": "sword"}],
		"privacy": {"guild": "friends"}}


func _init() -> void:
	await process_frame
	var app = App.new()
	root.add_child(app)
	for i in 3:
		await process_frame
	check(app.module_manager.get_state("identity") == "enabled", "identity is enabled")
	var provider = app.module_manager.modules["identity"]["provider"]
	var transport := FakeTransport.new()
	app.auth.account = {"username": "ann", "user_id": "100-0001"}
	var context: Dictionary = app.dashboard_context()
	context["transport"] = transport
	# The card.
	var card: Control = app.module_manager.build_ui("social.identity", context)
	root.add_child(card)
	await process_frame
	check(transport.calls.has(["/v1/identity/view", {}]), "the card asks for your own identity")
	transport.completed.emit(own_view())
	await process_frame
	var shown := texts(card)
	check(card.find_child("IdentityName", true, false).text == "ann" and card.find_child("IdentityTitle", true, false).text == "the Veteran", "name and worn title")
	check(card.find_children("Badge_*", "", true, false).size() == 3, "one framed badge per earned badge")
	check((card.find_child("PresencePicker", true, false) != null or "● In game" in shown) and "Playing Ironclad: New World as Aria" in shown, "your status (the picker when presence runs) and what you are playing")
	check("Iron Wolves\nOfficer" in shown and card.find_child("IdentityGuild", true, false).get_child(0).get_script() != null, "guild, rank and its crest")
	check("Level 52 Archer  •  Rebirth 1  •  Seasonal" in shown, "character, level, rebirths and version: %s" % shown)
	# The showcase window and its preview.
	card.find_child("OpenShowcase", true, false).pressed.emit()
	await process_frame
	var window = provider.showcase_window
	check(is_instance_valid(window) and window.find_children("*", "SubViewport", true, false).size() == 1, "SHOWCASE opens the window with its own 3D preview")
	check("Azure Sword" in texts(window) and "EQUIPPED" in texts(window), "it lists what is equipped")
	window.find_child("CloseShowcase", true, false).pressed.emit()
	await process_frame
	await process_frame
	check(not is_instance_valid(window) and root.find_children("*", "SubViewport", true, false).is_empty(), "closing frees the preview: nothing renders after")
	# Your profile section: title picker and privacy.
	var section: Control = app.module_manager.build_ui("profile.identity", context)
	root.add_child(section)
	await process_frame
	var picker: OptionButton = section.find_child("TitlePicker", true, false)
	check(picker.item_count == 3 and picker.get_item_text(picker.selected) == "the Veteran", "the title picker lists earned titles and shows the worn one")
	transport.calls.clear()
	picker.item_selected.emit(1)
	check(transport.calls == [["/v1/identity/title", {"title": "level_10"}]], "choosing a title saves it: %s" % str(transport.calls))
	var guild_choice: OptionButton = section.find_child("Privacy_guild", true, false)
	check(guild_choice.selected == 1 and section.find_child("Privacy_gear", true, false).selected == 0, "privacy choices show the saved settings")
	transport.calls.clear()
	guild_choice.item_selected.emit(2)
	check(transport.calls == [["/v1/identity/privacy", {"guild": "private"}]], "changing one saves it")
	# Another player's profile: their card, no controls.
	var other_context := context.duplicate()
	other_context["identity_user"] = "bob"
	var other: Control = app.module_manager.build_ui("profile.identity", other_context)
	root.add_child(other)
	await process_frame
	check(transport.calls.back()[0] == "/v1/identity/view?user_id=bob", "another profile asks for that player")
	transport.completed.emit({"ok": true, "path": "/v1/identity/view?user_id=bob", "owner": {"username": "bob"}, "title": "", "badges": []})
	await process_frame
	check(other.find_child("TitlePicker", true, false) == null and other.find_child("ProfileShowcase", true, false) == null, "no controls, and no showcase while their character is hidden")
	transport.completed.emit({"ok": true, "path": "/v1/identity/view?user_id=bob", "owner": "odd", "character": 5})
	transport.completed.emit({"ok": false, "path": "/v1/identity/view?user_id=zed", "message": "No such player."})
	check(is_instance_valid(other), "odd and refused replies break nothing")
	# Switched off: the dashboard falls back to the plain account card.
	for node in [card, section, other]:
		node.queue_free()
	check(app.module_manager.disable("identity"), "identity switches off")
	check(app.module_manager.build_ui("social.identity", context) == null, "without it there is no identity card")
	app.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
