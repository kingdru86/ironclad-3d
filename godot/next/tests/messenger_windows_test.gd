extends SceneTree

## The messenger windows build, show server data safely and clean up after themselves.
## Covers: a chat thread (including entries that are not dictionaries), a room that receives
## overlapping and malformed replies, the member selection surviving a refresh, a failed
## poll explained once instead of on every poll, and a closed window being freed after
## telling its owner once even when closed twice.

const MessengerStyle = preload("res://modules/messenger/messenger_style.gd")
const ChatWindow = preload("res://modules/messenger/chat_window.gd")
const RoomWindow = preload("res://modules/messenger/room_window.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("verify")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func verify() -> void:
	var appearance = load("res://scripts/appearance_service.gd").new()
	var style = MessengerStyle.new(appearance, 1.0)
	await _check_chat(style)
	await _check_room(style)
	await _check_close(style)
	print("Messenger windows: %d failures" % failures)
	quit(1 if failures > 0 else 0)


func _check_chat(style) -> void:
	var window = ChatWindow.new()
	root.add_child(window)
	window.setup(style, "", Vector2i(340, 440), Vector2i(10, 10))
	window.build("ann")
	var sent := []
	window.send_message = func(peer, text): sent.append([peer, text])
	window.report_message = func(_peer, _id, _reason): pass
	window.show_thread([
		{"id": 1, "mine": false, "body": "hi [b]there[/b]", "deleted": false, "at": 0},
		{"id": 2, "mine": true, "body": "hello", "deleted": false, "at": 60},
	])
	await process_frame
	var text: String = window.log.get_parsed_text()
	check(text.contains("hi [b]there[/b]"), "message text is shown literally, not as markup")
	check(text.contains("You: hello") and text.contains("ann: hi"), "both senders are labelled")
	check(text.contains("UTC"), "times say they are UTC")
	window.show_thread([7, "oops", {"id": 3, "mine": "yes", "body": "odd", "deleted": false, "at": 120}])
	await process_frame
	text = window.log.get_parsed_text()
	check(text.contains("ann: odd"), "entries that are not dictionaries are skipped, and a non-bool `mine` is not mine")
	window.input.text = "  typed  "
	window._send()
	check(sent == [["ann", "typed"]], "sending passes the trimmed text to the owner: %s" % str(sent))
	window.queue_free()


func _check_room(style) -> void:
	var window = RoomWindow.new()
	root.add_child(window)
	window.setup(style, "", Vector2i(460, 460), Vector2i(10, 10))
	window.build("lobby", "Lobby", "me")
	var first := {
		"room": {"owner": "", "topic": "Say hello"},
		"messages": [{"id": 1, "from": "bob", "body": "one", "system": false, "deleted": false}],
		"members": ["bob", "me"], "newest": 1,
	}
	window.show_messages(first)
	window.show_messages(first)  # an overlapping poll returns the same lines again
	check(window.log.get_parsed_text().count("one") == 1, "an overlapping poll does not repeat a line")
	check(window.after == 1, "the cursor moves to the newest id")
	window.members.select(0)
	window.show_messages({"room": {}, "messages": [], "members": ["bob", "me"], "newest": 1})
	check(window._selected_member() == "bob", "the selected member stays selected after a refresh")
	window.show_messages({"room": "oops", "messages": "oops", "members": 7})
	check(window.members.item_count == 0, "malformed replies are ignored instead of crashing")
	window.show_messages({"messages": [{"system": true, "body": "local notice"}]})
	window.show_messages({"messages": [{"system": true, "body": "local notice"}]})
	check(window.log.get_parsed_text().count("local notice") == 2, "lines without an id are always shown")
	for _poll in range(3):
		window.show_error("Room not found.")
	check(window.log.get_parsed_text().count("Room not found.") == 1, "a failed poll is explained once, not on every poll")
	window.show_messages({"messages": [], "members": []})
	window.show_error("Room not found.")
	check(window.log.get_parsed_text().count("Room not found.") == 2, "after a good reply the explanation can appear again")
	window.queue_free()


func _check_close(style) -> void:
	var window = ChatWindow.new()
	root.add_child(window)
	window.setup(style, "", Vector2i(340, 440), Vector2i(10, 10))
	window.build("ann")
	var closed_with := []
	window.closed.connect(func(w): closed_with.append(w))
	window.close()
	window.close()  # a second click before the window is freed
	check(closed_with.size() == 1, "closing tells the owner once")
	await process_frame
	await process_frame
	check(not is_instance_valid(window), "a closed window is freed, not just hidden")
