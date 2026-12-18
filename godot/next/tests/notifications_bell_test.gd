extends SceneTree

## The notifications family: the bell shows the store's list, goes where an entry points, sends
## only the requests it should, and survives odd replies; the parent works alone, each part
## works with only the parent, and the module manager starts the parts after the parent.
## It runs against a stand-in for the app.

const Hub = preload("res://modules/notifications/provider.gd")
const DeliveryPart = preload("res://modules/notifications/delivery/provider.gd")
const BellPart = preload("res://modules/notifications/bell/provider.gd")
const RulesPart = preload("res://modules/notifications/rules/provider.gd")
const PARTS := ["notifications-delivery", "notifications-bell", "notifications-rules"]
const PART_SCRIPTS := {"notifications-delivery": DeliveryPart, "notifications-bell": BellPart, "notifications-rules": RulesPart}
const LIST := {"ok": true, "path": "/v1/notifications/list", "unread": 2, "muted": ["reaction"], "notifications": [
	{"id": 3, "kind": "message", "text": "bob sent you 2 messages.", "target": "chat:bob", "read": false},
	{"id": 2, "kind": "friend_request", "text": "cat sent you a friend request.", "target": "friends", "read": false},
	{"id": 1, "kind": "comment", "text": "dee commented on your post.", "target": "post:abc", "read": true},
	"not an entry",
]}

var failures := 0


class FakeTransport:
	extends RefCounted
	var session_token := "token"
	var calls: Array = []

	func call_module(path: String, body: Dictionary = {}, _method := 2) -> void:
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


## Starts the parent and the named parts. Returns {id: part}; the parent is under "hub".
func start(ids: Array) -> Dictionary:
	var hub = Hub.new()
	hub.module_enable(null)
	var started := {"hub": hub}
	for id in PARTS:
		if id in ids:
			started[id] = PART_SCRIPTS[id].new()
			started[id].module_enable(null)
	return started


func stop(started: Dictionary) -> void:
	for id in PARTS:
		if started.has(id):
			started[id].module_disable(null)
	started.hub.module_disable(null)


func verify() -> void:
	var app := FakeApp.new()
	root.add_child(app)

	# A part whose parent is missing does nothing and does not fail.
	check(Hub.hub() == null, "no hub before the parent starts")
	for id in PARTS:
		var orphan = PART_SCRIPTS[id].new()
		check(orphan.module_enable(null) and orphan.module_disable(null), "%s without its parent starts and stops quietly" % id)

	await _check_everything(app)
	await _check_parent_alone(app)
	await _check_each_part(app)
	_check_manager()
	app.free()
	print("Notification bell: %d failures" % failures)
	quit(1 if failures > 0 else 0)


func _check_everything(app) -> void:
	app.remote_auth.session_token = "token"
	var started := start(PARTS)
	var hub = started.hub
	hub.app_tick(0.1, app)
	check(app.remote_auth.calls == [["/v1/notifications/list", {}]], "signing in asks for the list at once: %s" % str(app.remote_auth.calls))
	var bell = started["notifications-bell"].bell
	check(bell != null and bell.bell.text == "ALERTS", "the bell shows, with no count while nothing is unread")

	hub.app_reply(LIST, app)
	check(bell.bell.text == "ALERTS (2)", "the bell shows the unread count: %s" % bell.bell.text)
	bell._toggle_panel()
	check(bell.panel.visible, "clicking the bell opens the list")
	check(app.remote_auth.calls.back()[0] == "/v1/notifications/list", "opening asks for fresh data")
	await process_frame
	await process_frame
	check(bell.list_box.get_child_count() == 3, "one row per real entry, bad ones skipped: %d" % bell.list_box.get_child_count())
	check(bell.list_box.get_child(0).text.begins_with("● ") and bell.list_box.get_child(2).text.begins_with("   "), "unread rows are marked")
	var checks: Dictionary = started["notifications-rules"].checks
	check(checks["Reactions"].button_pressed == false and checks["Comments"].button_pressed and checks["Friends"].button_pressed and checks["Reactions"].text == "✗ Reactions", "muted kinds show as unchecked")

	app.remote_auth.calls.clear()
	bell.open(hub.items[0])
	check(app.remote_auth.calls == [["/v1/notifications/read", {"ids": [3]}]], "opening an unread entry marks only it read: %s" % str(app.remote_auth.calls))
	check(app.opened == ["messages:bob"], "a message entry opens that chat: %s" % str(app.opened))
	check(not bell.panel.visible, "the list closes after choosing an entry")
	app.remote_auth.calls.clear()
	bell.open(hub.items[2])
	check(app.remote_auth.calls.is_empty(), "an entry that is already read sends nothing")
	check(app.opened.back() == "home", "a post entry goes home")
	bell.open(hub.items[1])
	check(app.opened.back() == "friends", "a friend entry opens friends")

	checks["Messages"].button_pressed = false
	check(app.remote_auth.calls.back() == ["/v1/notifications/settings", {"muted": ["message", "reaction"]}], "muting keeps kinds without a checkbox: %s" % str(app.remote_auth.calls.back()))
	app.remote_auth.calls.clear()
	var mark_all: Button = bell.button("x", func(): hub.mark_read())
	mark_all.pressed.emit()
	mark_all.free()
	check(app.remote_auth.calls == [["/v1/notifications/read", {"all": true}]], "MARK ALL READ marks everything")

	for odd in [{"ok": true, "path": "/v1/notifications/list", "notifications": "x", "muted": 5, "unread": "many"}, {"ok": false, "path": "/v1/notifications/list"}]:
		hub.app_reply(odd, app)
	check(hub.items.is_empty() and hub.unread == 0, "odd replies are treated as empty")
	app.remote_auth.calls.clear()
	hub.app_reply({"ok": true, "path": "/v1/notifications/read", "unread": 0}, app)
	check(app.remote_auth.calls.back()[0] == "/v1/notifications/list", "after a change the list is requested again")
	check(hub.open_panel(), "the dashboard button opens the bell's list")

	# Signing out removes the bell and empties the store.
	hub.app_reply(LIST, app)
	app.remote_auth.session_token = ""
	hub.app_tick(0.1, app)
	check(started["notifications-bell"].bell == null and hub.items.is_empty() and hub.unread == 0, "signing out removes the bell and forgets the list")
	check(not hub.open_panel(), "with nobody signed in the dashboard falls back")
	stop(started)
	await process_frame


func _check_parent_alone(app) -> void:
	app.remote_auth.session_token = "token"
	app.remote_auth.calls.clear()
	var started := start([])
	var hub = started.hub
	hub.app_tick(31.0, app)
	check(app.remote_auth.calls.is_empty(), "the parent alone asks for nothing")
	hub.app_reply(LIST, app)
	check(hub.unread == 2 and hub.items.size() == 4, "the parent alone still keeps the state it is given")
	check(not hub.open_panel(), "no bell: the dashboard falls back to its page")
	hub.open_entry(hub.items[0])
	check(app.remote_auth.calls == [["/v1/notifications/read", {"ids": [3]}]] and app.opened.size() == 3, "choosing an entry only marks it read")
	stop(started)


func _check_each_part(app) -> void:
	app.remote_auth.session_token = "token"
	# Delivery alone: polls on time, nothing shown.
	var started := start(["notifications-delivery"])
	app.remote_auth.calls.clear()
	started.hub.app_tick(0.1, app)
	started.hub.app_tick(10.0, app)
	check(app.remote_auth.calls.size() == 1, "delivery asks once, then waits")
	started.hub.app_tick(21.0, app)
	check(app.remote_auth.calls.size() == 2, "and again after POLL_SECONDS")
	stop(started)

	# Bell alone: a bell without switches, filled only when the store is given a list.
	started = start(["notifications-bell"])
	started.hub.app_tick(0.1, app)
	var bell = started["notifications-bell"].bell
	check(bell != null and not bell.settings_box.visible, "bell alone: no switches under the list")
	started.hub.app_reply(LIST, app)
	check(bell.bell.text == "ALERTS (2)", "bell alone shows what the store holds")
	var opened: int = app.opened.size()
	bell.open(started.hub.items[1])
	check(app.opened.size() == opened, "bell alone: an entry goes nowhere")
	stop(started)
	await process_frame
	check(not is_instance_valid(bell), "switching the bell off removes it")

	# Rules alone: nothing to show switches in, but entries still go where they point.
	started = start(["notifications-rules"])
	started.hub.app_tick(0.1, app)
	started.hub.open_entry({"id": 9, "target": "friends", "read": true})
	check(app.opened.back() == "friends", "rules alone: an entry goes where it points")
	stop(started)


func _check_manager() -> void:
	var manager = load("res://scripts/module_manager.gd").new()
	var stubs := {}
	for id in ["core-auth", "core-social", "core-world"]:
		stubs[id] = RefCounted.new()
	manager.initialize_catalog("res://modules/modules.json", stubs)
	var running: bool = manager.get_state("notifications") == "enabled"
	for id in PARTS:
		running = running and manager.get_state(id) == "enabled"
	check(running, "the parent and all three parts start")
	var live = Hub.hub()
	check(live != null and live.parts.size() == 3, "every part registered with the hub")
	check(not manager.disable("notifications"), "the parent cannot stop while parts run")
	var stopped := true
	for id in PARTS:
		stopped = stopped and manager.disable(id)
	check(stopped and live.parts.is_empty(), "each part stops on its own and leaves the hub")
	check(manager.disable("notifications") and Hub.hub() == null, "then the parent stops")
	check(manager.get_state("core-auth") == "enabled", "the rest of the game is unaffected")
	# Switch every module off, so no module hub is left in Engine metadata at exit.
	var ids: Array = manager.modules.keys()
	ids.reverse()
	for id in ids:
		if manager.get_state(id) == "enabled" and not str(id).begins_with("core-"):
			manager.disable(id)
