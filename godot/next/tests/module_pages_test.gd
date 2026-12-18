extends SceneTree

## The Groups, Events, Collections and Showcase pages draw what the server sends, send the
## right requests when buttons are used, ignore replies for other modules, survive odd data
## and stop listening when removed. They run against a stand-in for the server connection.

const GroupsProvider = preload("res://modules/groups/provider.gd")
const EventsProvider = preload("res://modules/events/provider.gd")
const LibraryProvider = preload("res://modules/library/provider.gd")
const ShowcaseProvider = preload("res://modules/showcase/provider.gd")
const StaffProvider = preload("res://modules/staff-console/provider.gd")

var failures := 0


class FakeTransport:
	extends RefCounted
	signal completed(result: Dictionary)
	var session_token := "token"
	var calls: Array = []

	func call_module(path: String, body: Dictionary = {}, _method := 2) -> void:
		calls.append([path, body])


func _initialize() -> void:
	call_deferred("verify")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func context(transport) -> Dictionary:
	return {"transport": transport, "appearance": load("res://scripts/appearance_service.gd").new()}


func texts(node: Node) -> String:
	var found := ""
	for child in node.find_children("*", "", true, false):
		if child is Label:
			found += child.text + "\n"
		elif child is Button:
			found += "[" + child.text + "]\n"
	return found


func press(node: Node, caption: String) -> void:
	for child in node.find_children("*", "Button", true, false):
		if child.text == caption:
			child.pressed.emit()
			return
	failures += 1
	printerr("FAIL: no button '%s' in:\n%s" % [caption, texts(node)])


func verify() -> void:
	await _groups()
	await _events()
	await _library()
	await _showcase()
	await _staff()
	print("Module pages: %d failures" % failures)
	quit(1 if failures > 0 else 0)


func _groups() -> void:
	var transport := FakeTransport.new()
	var page = GroupsProvider.new().build_page(context(transport))
	root.add_child(page)
	await process_frame
	check(transport.calls[0][0] == "/v1/groups/list", "opening asks for the lists")
	transport.completed.emit({"ok": true, "path": "/v1/groups/list",
		"mine": [{"id": "g1", "name": "Raid Team", "member_count": 2}, "junk"],
		"invitations": [{"id": "g2", "name": "Inner Circle", "member_count": 1}],
		"discover": [{"id": "g3", "name": "Open House", "member_count": 7}]})
	var text := texts(page)
	check(text.contains("Raid Team  (2 members)") and text.contains("Inner Circle") and text.contains("Open House"), "all three lists are drawn:\n" + text)
	transport.calls.clear()
	press(page, "JOIN")
	check(transport.calls[0] == ["/v1/groups/join", {"id": "g2"}], "JOIN sends the group id: %s" % str(transport.calls))
	transport.calls.clear()
	transport.completed.emit({"ok": true, "path": "/v1/groups/join", "group": {}})
	check(transport.calls[0][0] == "/v1/groups/list", "after a change the lists are requested again")
	page._name_field.text = "New Group"
	page._invite_only.button_pressed = true
	transport.calls.clear()
	press(page, "CREATE GROUP")
	check(transport.calls[0] == ["/v1/groups/create", {"name": "New Group", "description": "", "visibility": "invite"}], "create sends the form: %s" % str(transport.calls))
	transport.completed.emit({"ok": true, "path": "/v1/groups/detail?id=g1", "group": {"id": "g1", "name": "Raid Team", "description": "d", "is_owner": true, "owner": "ann", "members": [{"username": "ann", "user_id": "1"}, {"username": "bob", "user_id": "2"}]}})
	check(texts(page).contains("[REMOVE]") and texts(page).contains("[DELETE GROUP]"), "the owner sees the owner tools")
	transport.completed.emit({"ok": true, "path": "/v1/groups/detail?id=g1", "group": {"id": "g1", "name": "Raid Team", "is_owner": false, "members": "oops"}})
	check(texts(page).contains("[LEAVE GROUP]") and not texts(page).contains("[REMOVE]"), "a member sees leave, not owner tools")
	transport.completed.emit({"ok": false, "path": "/v1/groups/join", "message": "This group is full."})
	check(page.notice.text == "This group is full.", "a failure shows the server's message")
	var before := transport.calls.size()
	transport.completed.emit({"ok": true, "path": "/v1/events/list", "events": []})
	check(transport.calls.size() == before, "replies for other modules are ignored")
	transport.completed.emit({"ok": true, "path": "/v1/groups/list", "mine": 5, "invitations": null, "discover": "x"})
	check(texts(page).contains("Nothing here yet."), "odd data draws empty lists")
	page.queue_free()
	await process_frame
	check(transport.completed.get_connections().is_empty(), "a removed page stops listening")


func _events() -> void:
	var transport := FakeTransport.new()
	var page = EventsProvider.new().build_page(context(transport))
	root.add_child(page)
	await process_frame
	transport.completed.emit({"ok": true, "path": "/v1/events/list", "events": [
		{"id": "e1", "title": "Raid night", "description": "Bring snacks", "owner": "ann", "starts_at": 1900000000, "going": 2, "maybe": 1, "mine": "going", "is_owner": true},
		"junk", {"id": "e2", "title": "Meetup", "owner": "bob", "starts_at": "soon", "going": "many"}]})
	var text := texts(page)
	check(text.contains("Raid night") and text.contains("2 going, 1 maybe") and text.contains("[✓ GOING]") and text.contains("[CANCEL EVENT]"), "event card shows counts, my answer and owner tools:\n" + text)
	check(text.contains("Meetup") and text.contains("0 going"), "odd numbers are shown as zero")
	transport.calls.clear()
	press(page, "MAYBE")
	check(transport.calls[0] == ["/v1/events/answer", {"id": "e1", "answer": "maybe"}], "an answer button sends the answer")
	transport.calls.clear()
	page._title_field.text = "Party"
	page._hours_field.text = "soon"
	press(page, "CREATE EVENT")
	check(transport.calls.is_empty() and page.notice.text.contains("hours"), "a start time that is not a number is not sent")
	page._hours_field.text = "2"
	press(page, "CREATE EVENT")
	var sent: Dictionary = transport.calls[0][1]
	check(transport.calls[0][0] == "/v1/events/create" and sent["title"] == "Party" and sent["visibility"] == "public" and absf(float(sent["starts_at"]) - Time.get_unix_time_from_system() - 7200.0) < 5.0, "create sends a start time two hours ahead: %s" % str(sent))
	page.queue_free()
	await process_frame


func _library() -> void:
	var transport := FakeTransport.new()
	var page = LibraryProvider.new().build_page(context(transport))
	root.add_child(page)
	await process_frame
	transport.completed.emit({"ok": true, "path": "/v1/library/mine",
		"games": [{"id": "ironclad-3d", "name": "Ironclad 3D", "available": true, "favorite": true}, {"id": "old", "name": "old", "available": false, "favorite": false}],
		"catalog": [{"id": "ironclad-3d", "name": "Ironclad 3D"}, {"id": "second", "name": "Second Game"}],
		"collections": [{"name": "Favourites", "games": ["ironclad-3d"]}]})
	var text := texts(page)
	check(text.contains("Ironclad 3D") and text.contains("(unavailable)") and text.contains("Favourites: Ironclad 3D"), "library and collection are drawn:\n" + text)
	check(text.contains("Second Game") and text.contains("[ADD]"), "games not yet owned can be added")
	transport.calls.clear()
	press(page, "ADD")
	check(transport.calls[0] == ["/v1/library/add", {"game_id": "second"}], "ADD sends the game id")
	press(page, "☆")
	check(transport.calls.back() == ["/v1/library/favorite", {"game_id": "old", "favorite": true}], "the star toggles favourite: %s" % str(transport.calls.back()))
	for box in page.find_children("*", "CheckBox", true, false):
		box.button_pressed = true
	page._collection_name.text = "All"
	transport.calls.clear()
	press(page, "SAVE COLLECTION WITH THE TICKED GAMES")
	check(transport.calls[0][0] == "/v1/library/collection/save" and transport.calls[0][1]["games"] == ["ironclad-3d", "old"], "ticked games are sent: %s" % str(transport.calls))
	transport.completed.emit({"ok": true, "path": "/v1/library/mine", "games": "x", "catalog": 3, "collections": [4]})
	check(texts(page).contains("Your library is empty."), "odd data draws an empty library")
	page.queue_free()
	await process_frame


func _showcase() -> void:
	var transport := FakeTransport.new()
	var ctx := context(transport)
	var own = ShowcaseProvider.new().build_page(ctx)
	root.add_child(own)
	await process_frame
	check(transport.calls[0][0] == "/v1/showcase/view", "your own showcase is requested without a user id")
	own.handle_reply({"ok": true, "path": "/v1/showcase/view", "showcase": {}, "characters": [{"name": "Ironhide", "class": "Warrior"}], "modes": ["standard"]})
	check(texts(own).contains("[SAVE SHOWCASE]"), "your own profile shows the editor")
	own._tagline.text = "Hold the line"
	own._highlights.text = "Level 10\n\n First kill "
	transport.calls.clear()
	press(own, "SAVE SHOWCASE")
	check(transport.calls[0] == ["/v1/showcase/save", {"character": "Ironhide", "mode": "standard", "tagline": "Hold the line", "highlights": ["Level 10", "First kill"], "visibility": "public"}], "save sends clean fields: %s" % str(transport.calls))
	transport.calls.clear()
	own.handle_reply({"ok": true, "path": "/v1/showcase/save", "showcase": {}})
	check(transport.calls[0][0] == "/v1/showcase/view", "after saving the showcase is loaded again")
	own.handle_reply({"ok": true, "path": "/v1/showcase/view", "showcase": {}, "characters": [], "modes": ["standard"]})
	check(texts(own).contains("Create a character"), "with no characters the page says so")
	own.queue_free()
	var other = ShowcaseProvider.new().build_page(dict_with(ctx, "showcase_user", "395-1246"))
	root.add_child(other)
	await process_frame
	check(transport.calls.back()[0] == "/v1/showcase/view?user_id=395-1246", "another player's showcase is requested by id: %s" % str(transport.calls.back()))
	other.handle_reply({"ok": true, "path": "/v1/showcase/view", "showcase": {"character": {"name": "Ironhide", "class": "Warrior"}, "tagline": "Hold the line", "highlights": ["Level 10"]}})
	var text := texts(other)
	check(text.contains("Ironhide  the Warrior") and text.contains("Hold the line") and text.contains("• Level 10") and not text.contains("SAVE"), "another player's showcase is read-only:\n" + text)
	other.handle_reply({"ok": false, "path": "/v1/showcase/view", "message": "No showcase."})
	check(other.notice.text == "", "a hidden showcase says nothing")
	other.queue_free()
	await process_frame


func dict_with(source: Dictionary, key: String, value) -> Dictionary:
	var copy := source.duplicate()
	copy[key] = value
	return copy


func _staff() -> void:
	var transport := FakeTransport.new()
	var staff = StaffProvider.new()
	staff.module_enable(null)
	var staff_parts: Array = []
	for part in ["accounts", "audit", "reports", "modules"]:
		var provider = load("res://modules/staff-console/%s/provider.gd" % part).new()
		provider.module_enable(null)
		staff_parts.append(provider)
	var page = staff.build_page(context(transport))
	root.add_child(page)
	await process_frame
	check(transport.calls[0][0] == "/v1/admin/accounts", "the console opens on accounts")
	transport.completed.emit({"ok": true, "path": "/v1/admin/accounts",
		"accounts": [{"username": "ann", "user_id": "u1", "user_level": 10, "permission_overrides": {"grant": ["audit.read"], "deny": []}}, "junk", {"username": "bob", "user_id": "u2", "user_level": 30}]})
	check(texts(page).contains("ann") and texts(page).contains("bob"), "accounts are listed")
	press(page, "PERMISSIONS")
	check(texts(page).contains("audit.read: granted"), "the current override is shown")
	press(page, "DENY")
	check(transport.calls.back()[0] == "/v1/admin/account/permissions" and transport.calls.back()[1]["effect"] == "deny", "a permission button sends the effect")
	press(page, "MODERATOR")
	check(transport.calls.back()[0] == "/v1/admin/account/level", "a level button asks the server to change the level")
	check(transport.calls.back()[1]["user_level"] == 30 and transport.calls.back()[1]["user_id"] == "u1", "with that account and level")
	transport.completed.emit({"ok": false, "path": "/v1/admin/account/level", "message": "You do not have permission to do that."})
	check(texts(page).contains("do not have permission"), "the server's refusal is shown")
	press(page, "REPORTS")
	var asked := []
	for call in transport.calls:
		asked.append(call[0])
	check("/v1/messages/reports" in asked and "/v1/activity/reports" in asked, "the reports tab asks for both kinds")
	transport.completed.emit({"ok": true, "path": "/v1/activity/reports", "reports": [{"id": "r1", "author": "cat", "reason": "spam"}, 5]})
	transport.completed.emit({"ok": true, "path": "/v1/messages/reports", "reports": [{"id": "9-ann-3", "accused": "bob", "reason": "Spam"}]})
	press(page, "CLOSE REPORT")
	check(transport.calls.back() == ["/v1/messages/reports/resolve", {"report_id": "9-ann-3"}], "closing a message report names it")
	press(page, "REMOVE CONTENT")
	check(transport.calls.back()[1] == {"report_id": "r1", "remove_content": true}, "removing content names the report")
	press(page, "MODULES")
	transport.completed.emit({"ok": true, "path": "/v1/admin/modules", "modules": [{"id": "groups", "state": "enabled"}, null]})
	press(page, "TURN OFF")
	check(transport.calls.back() == ["/v1/admin/modules", {"id": "groups", "enabled": false}], "turning a module off sends its id")
	transport.completed.emit({"ok": true, "path": "/v1/other", "accounts": 5})
	page.queue_free()
	for provider in staff_parts:
		provider.module_disable(null)
	staff.module_disable(null)
