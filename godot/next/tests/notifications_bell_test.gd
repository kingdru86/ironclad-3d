extends SceneTree

## The notification bell shows the server's list, goes where an entry points, sends only
## the requests it should, and survives odd replies. It runs against a stand-in for the app.

const Bell = preload("res://modules/notifications/notification_bell.gd")
const Provider = preload("res://modules/notifications/provider.gd")

var failures := 0


class FakeTransport:
	extends RefCounted
	var session_token := "token"
	var calls: Array = []

	func call_module(path: String, body: Dictionary = {}, method := 2) -> void:
		calls.append([path, body])


class FakeApp:
	extends Node
	var appearance = preload("res://scripts/appearance_service.gd").new()
	var remote_auth = FakeTransport.new()
	var opened: Array = []
	var messenger_desktop = null

	func show_friends() -> void:
		opened.append("friends")

	func show_messages_to(friend: String) -> void:
		opened.append("messages:" + friend)

	func show_home() -> void:
		opened.append("home")

	func messenger_active() -> bool:
		return false


func _initialize() -> void:
	call_deferred("verify")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func verify() -> void:
	var app := FakeApp.new()
	root.add_child(app)
	var bell = Bell.new()
	app.add_child(bell)
	bell.setup(app)
	check(bell.bell.text == "ALERTS", "no count while nothing is unread")

	bell.on_reply({"ok": true, "path": "/v1/notifications/list", "unread": 2, "muted": ["reaction"], "notifications": [
		{"id": 3, "kind": "message", "text": "bob sent you 2 messages.", "target": "chat:bob", "read": false},
		{"id": 2, "kind": "friend_request", "text": "cat sent you a friend request.", "target": "friends", "read": false},
		{"id": 1, "kind": "comment", "text": "dee commented on your post.", "target": "post:abc", "read": true},
		"not an entry",
	]})
	check(bell.bell.text == "ALERTS (2)", "the bell shows the unread count: %s" % bell.bell.text)
	bell._toggle_panel()
	check(bell.panel.visible, "clicking the bell opens the list")
	check(app.remote_auth.calls.back()[0] == "/v1/notifications/list", "opening asks for fresh data")
	await process_frame
	await process_frame
	check(bell.list_box.get_child_count() == 3, "one row per real entry, bad ones skipped: %d" % bell.list_box.get_child_count())
	check(bell.list_box.get_child(0).text.begins_with("● ") and bell.list_box.get_child(2).text.begins_with("   "), "unread rows are marked")
	check(bell._checks["Reactions"].button_pressed == false and bell._checks["Comments"].button_pressed and bell._checks["Friends"].button_pressed and bell._checks["Reactions"].text == "✗ Reactions", "muted kinds show as unchecked")

	app.remote_auth.calls.clear()
	bell._open(bell._items[0])
	check(app.remote_auth.calls == [["/v1/notifications/read", {"ids": [3]}]], "opening an unread entry marks only it read: %s" % str(app.remote_auth.calls))
	check(app.opened == ["messages:bob"], "a message entry opens that chat: %s" % str(app.opened))
	check(not bell.panel.visible, "the list closes after choosing an entry")
	app.remote_auth.calls.clear()
	bell._open(bell._items[2])
	check(app.remote_auth.calls.is_empty(), "an entry that is already read sends nothing")
	check(app.opened.back() == "home", "a post entry goes home")
	bell._open(bell._items[1])
	check(app.opened.back() == "friends", "a friend entry opens friends")

	bell._checks["Messages"].button_pressed = false
	check(app.remote_auth.calls.back() == ["/v1/notifications/settings", {"muted": ["message", "reaction"]}], "muting keeps kinds without a checkbox: %s" % str(app.remote_auth.calls.back()))

	for odd in [{"ok": true, "path": "/v1/notifications/list", "notifications": "x", "muted": 5, "unread": "many"}, {"ok": false, "path": "/v1/notifications/list"}]:
		bell.on_reply(odd)
	check(bell._items.is_empty() and bell._unread == 0, "odd replies are treated as empty")
	app.remote_auth.calls.clear()
	bell.on_reply({"ok": true, "path": "/v1/notifications/read", "unread": 0})
	check(app.remote_auth.calls.back()[0] == "/v1/notifications/list", "after a change the list is requested again")

	# The provider shows the bell only while signed in and removes it afterwards.
	var provider = Provider.new()
	provider.module_enable(null)
	provider.app_tick(0.1, app)
	check(provider._bell != null, "the provider shows the bell while signed in")
	# Signed-in pages and the game show it; title, sign-in and character screens do not.
	for screen in [0, 1, 5]:
		provider._bell.show_for(screen)
		check(not provider._bell.bell.visible, "no bell on pre-game screen %d" % screen)
	provider._bell.panel.visible = true
	provider._bell.show_for(1)
	check(not provider._bell.panel.visible, "hiding the bell closes its list")
	for screen in [2, 3, 6]:
		provider._bell.show_for(screen)
		check(provider._bell.bell.visible, "bell shown on screen %d" % screen)
	app.remote_auth.session_token = ""
	provider.app_tick(0.1, app)
	check(provider._bell == null, "the bell goes away when signed out")
	provider.module_disable(null)
	print("Notification bell: %d failures" % failures)
	quit(1 if failures > 0 else 0)
