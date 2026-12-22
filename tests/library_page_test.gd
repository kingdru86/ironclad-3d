extends SceneTree

## The Collections page draws what the server sends, sends the right requests when buttons are
## used and survives odd data. Runs against a stand-in for the server connection.
## Run inside a project that has the module installed: godot --headless --script tests/library_page_test.gd

const LibraryProvider = preload("res://modules/library/provider.gd")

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
	await _library()
	print("library page test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)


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
