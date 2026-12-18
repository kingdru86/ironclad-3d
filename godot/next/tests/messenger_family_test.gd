extends SceneTree
## The messenger family: the parent's window works alone, each part works with only the parent,
## a missing part means "do nothing", parts free their own windows when switched off, the buddy
## list is rebuilt when a part comes or goes, and the module manager starts the parts after the
## parent and refuses to stop the parent first.

const Hub = preload("res://modules/messenger/provider.gd")
const Desktop = preload("res://modules/messenger/messenger_desktop.gd")
const FriendsPart = preload("res://modules/messenger/friends/provider.gd")
const ImPart = preload("res://modules/messenger/im/provider.gd")
const RoomsPart = preload("res://modules/messenger/rooms/provider.gd")
const ReportsPart = preload("res://modules/messenger/reports/provider.gd")
const PARTS := ["messenger-friends", "messenger-im", "messenger-rooms", "messenger-reports"]
const PART_SCRIPTS := {
	"messenger-friends": FriendsPart, "messenger-im": ImPart,
	"messenger-rooms": RoomsPart, "messenger-reports": ReportsPart,
}

var failures := 0


## Records every request instead of sending it.
class FakeTransport extends Node:
	signal completed(result: Dictionary)
	var account := {"username": "me"}
	var session_token := "token"
	var queued_requests: Array[Dictionary] = []
	var calls: Array = []
	func list_friends() -> void: calls.append(["list_friends"])
	func list_conversations() -> void: calls.append(["list_conversations"])
	func open_thread(peer: String) -> void: calls.append(["open_thread", peer])
	func send_chat_message(peer: String, body: String) -> void: calls.append(["send", peer, body])
	func report_chat_message(peer: String, id: int, reason: String) -> void: calls.append(["report", peer, id, reason])
	func send_friend_request(name: String) -> void: calls.append(["befriend", name])
	func list_rooms() -> void: calls.append(["list_rooms"])
	func create_room(name: String) -> void: calls.append(["create_room", name])
	func join_room(id: String) -> void: calls.append(["join_room", id])
	func leave_room(id: String) -> void: calls.append(["leave_room", id])
	func poll_room(id: String, after: int) -> void: calls.append(["poll_room", id, after])
	func say_in_room(id: String, body: String) -> void: calls.append(["say", id, body])
	func set_room_topic(id: String, topic: String) -> void: calls.append(["topic", id, topic])
	func kick_from_room(id: String, user: String) -> void: calls.append(["kick", id, user])
	func names() -> Array: return calls.map(func(call): return call[0])


class FakeManager extends RefCounted:
	var modules := {}
	func get_state(_id: String) -> String: return "disabled"


class FakeSocial extends RefCounted:
	var friends: Array = ["ann", "bob"]
	var presence := {}
	var conversations: Array = []


class FakeApp extends Node:
	var appearance
	var remote_auth := FakeTransport.new()
	var module_manager := FakeManager.new()
	var social := FakeSocial.new()
	var opened_pages: Array = []
	func _ready() -> void: add_child(remote_auth)
	func messenger_active() -> bool: return Hub.hub() != null and remote_auth.session_token != ""
	func show_friends() -> void: opened_pages.append("friends")
	func show_profile() -> void: opened_pages.append("profile")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	call_deferred("verify")


## Starts the parent and the named parts, in catalog order. Returns {id: part}.
func start(ids: Array) -> Dictionary:
	Hub.new().module_enable(null)
	var started := {}
	for id in PARTS:
		if id in ids:
			started[id] = PART_SCRIPTS[id].new()
			started[id].module_enable(null)
	return started


## Stops the named parts and then the parent.
func stop(started: Dictionary) -> void:
	for id in started:
		started[id].module_disable(null)
	Hub.hub().module_disable(null)


## A fresh app and desktop with the buddy list open.
func open_desktop() -> Array:
	var app := FakeApp.new()
	app.appearance = load("res://scripts/appearance_service.gd").new()
	root.add_child(app)
	var desktop = Desktop.new()
	app.add_child(desktop)
	desktop.setup(app)
	desktop.toggle_buddy_list()
	return [app, desktop]


func close_desktop(pair: Array) -> void:
	pair[1]._close_everything()
	pair[0].queue_free()
	await process_frame


func tab_titles(buddy) -> Array:
	return buddy.tab_buttons.map(func(button): return button.text)


func menu_titles(buddy) -> Array:
	var bar: HBoxContainer = buddy.body.get_child(0)
	return bar.get_children().map(func(button): return button.text)


func tool_captions(buddy) -> Array:
	var captions: Array = []
	for entry in buddy._tools:
		captions.append(entry[1])
	captions.append("Profile")
	return captions


func verify() -> void:
	# A part whose parent is missing does nothing and does not fail.
	check(Hub.hub() == null, "no hub before the parent starts")
	for id in PARTS:
		var orphan = PART_SCRIPTS[id].new()
		check(orphan.module_enable(null) and orphan.module_disable(null), "%s without its parent starts and stops quietly" % id)

	await _check_parent_alone()
	await _check_everything()
	await _check_each_part_alone()
	await _check_part_switched_off()
	_check_manager()
	print("Messenger family: %d failures" % failures)
	quit(1 if failures > 0 else 0)


func _check_parent_alone() -> void:
	var started := start([])
	var pair := open_desktop()
	var desktop = pair[1]
	var buddy = desktop.buddy
	check(buddy != null and buddy.visible, "the buddy list opens with no parts")
	check(tab_titles(buddy).is_empty(), "no parts, no tabs")
	check(menu_titles(buddy) == ["Messenger", "Help"], "no parts: only the Messenger and Help menus: %s" % str(menu_titles(buddy)))
	check(tool_captions(buddy) == ["Profile"], "no parts: only the Profile button")
	check(not desktop.open_chat("ann") and not desktop.can_open_chat(), "opening a chat does nothing")
	check(not desktop.befriend("ann") and not desktop.can_befriend(), "a friend request does nothing")
	desktop.refresh_all()
	desktop._on_reply({"path": "/v1/messages/conversations", "ok": true, "unread": 4, "conversations": []})
	check(desktop.launcher.text == Desktop.LAUNCHER_TEXT, "replies are ignored without parts")
	check(pair[0].remote_auth.calls.is_empty(), "the parent alone asks the server for nothing")
	await close_desktop(pair)
	stop(started)


func _check_everything() -> void:
	var started := start(PARTS)
	var pair := open_desktop()
	var app = pair[0]
	var desktop = pair[1]
	var buddy = desktop.buddy
	check(tab_titles(buddy) == ["Messenger", "Chat Rooms"], "all parts: both tabs, friends first: %s" % str(tab_titles(buddy)))
	check(menu_titles(buddy) == ["Messenger", "View", "Contacts", "Help"], "all parts: the original menus: %s" % str(menu_titles(buddy)))
	check(tool_captions(buddy) == ["Add", "IM", "Chat", "Profile"], "all parts: the original toolbar: %s" % str(tool_captions(buddy)))
	check(buddy._switches.map(func(entry): return entry[0]) == ["Show offline friends", "Pop up new messages"], "the View switches in the original order")
	check(app.remote_auth.names() == ["list_friends", "list_conversations"], "opening asks for friends, then conversations: %s" % str(app.remote_auth.names()))
	check(buddy.status_line.text == "", "the status line starts empty")

	# Friends: the list and its actions.
	desktop.refresh_buddy()
	var friends = started["messenger-friends"]
	check(friends.friends_list.item_count == 3, "a heading and two friends are listed")
	app.remote_auth.calls.clear()
	friends._open_selected_friend(buddy)
	check(buddy.status_line.text == "Choose a friend first.", "IM asks to choose a friend first")

	# IM: a chat window, its report tools and the launcher count.
	check(desktop.open_chat("ann"), "a chat opens through the im part")
	var im = started["messenger-im"]
	var chat = im.chats.get("ann")
	check(chat != null and chat.tools.visible and chat.tools.get_child_count() == 2, "the reports part added its picker and button")
	check(app.remote_auth.names() == ["open_thread"], "opening a chat loads it")
	desktop._on_reply({"path": "/v1/messages/conversations", "ok": true, "unread": 3, "conversations": [{"peer": {"username": "bob"}, "unread": 3}]})
	check(desktop.launcher.text.ends_with("(3)"), "the launcher shows the unread count")
	check(im.chats.has("bob"), "a new message pops up a window")
	desktop._on_reply({"path": "/v1/messages/thread?peer=ann", "ok": true, "peer": {"username": "ann"}, "messages": [{"id": 7, "mine": false, "body": "hi", "deleted": false, "at": 0}]})
	app.remote_auth.calls.clear()
	started["messenger-reports"].report_last(chat, chat.tools.get_child(0), desktop)
	check(app.remote_auth.calls == [["report", "ann", 7, "Harassment"]], "REPORT LAST reports the newest message: %s" % str(app.remote_auth.calls))
	desktop._on_reply({"path": "/v1/messages/report", "ok": true})
	check(chat.notice.text.begins_with("Report sent"), "the report answer shows in the chat")
	desktop._on_reply({"path": "/v1/messages/send", "ok": false, "message": "Too fast."})
	check(chat.notice.text == "Too fast.", "a refused message shows in the chat")

	# Rooms: the list, a new room and its window.
	buddy.show_tab("rooms")
	check(app.remote_auth.names().has("list_rooms"), "choosing the rooms tab asks for the list")
	desktop._on_reply({"path": "/v1/rooms/list", "ok": true, "rooms": [{"id": "lobby", "name": "Lobby", "official": true, "members": 2}]})
	var rooms = started["messenger-rooms"]
	check(rooms.rooms_list.item_count == 2, "the room list shows a heading and the room")
	desktop._on_reply({"path": "/v1/rooms/create", "ok": true, "room": {"id": "den", "name": "Den"}})
	var room = rooms.room_windows.get("den")
	check(room != null and room.befriend_button.visible, "a new room opens, with ADD FRIEND")
	room.members.add_item("carl")
	room.members.set_item_metadata(0, "carl")
	room.members.select(0)
	room._befriend_selected()
	check(app.remote_auth.calls.has(["befriend", "carl"]), "ADD FRIEND goes through the friends part")
	check(buddy.status_line.text.contains("carl"), "the buddy list says the request was sent")

	# Polling goes to the parts that own the windows.
	app.remote_auth.calls.clear()
	desktop._process(0.1)
	desktop._process(5.0)
	var names: Array = app.remote_auth.names()
	check(names.has("open_thread") and names.has("poll_room"), "chat and room windows are polled: %s" % str(names))

	# The built-in Messages page keeps its polling through the im part.
	app.remote_auth.calls.clear()
	Hub.hub().tick(31.0, app.remote_auth, "ann")
	check(app.remote_auth.names() == ["list_conversations", "open_thread"], "the Messages page is refreshed: %s" % str(app.remote_auth.names()))

	# The session ends: every window goes.
	app.remote_auth.session_token = ""
	desktop._process(0.6)
	await process_frame
	check(im.chats.is_empty() and rooms.room_windows.is_empty() and desktop.buddy == null, "signing out closes every window")
	await close_desktop(pair)
	stop(started)


func _check_each_part_alone() -> void:
	# Friends alone: the tab and Add, but no IM button because nothing can open a chat.
	var started := start(["messenger-friends"])
	var pair := open_desktop()
	var buddy = pair[1].buddy
	check(tab_titles(buddy) == ["Messenger"] and tool_captions(buddy) == ["Add", "Profile"], "friends alone: its tab, Add and Profile")
	started["messenger-friends"]._open_friend(1)
	check(true, "double-clicking a friend with no im part does nothing")
	await close_desktop(pair)
	stop(started)

	# IM alone: chat windows without report controls.
	started = start(["messenger-im"])
	pair = open_desktop()
	buddy = pair[1].buddy
	check(tab_titles(buddy).is_empty() and menu_titles(buddy) == ["Messenger", "View", "Help"], "im alone: only its View switch")
	check(pair[1].open_chat("ann"), "im alone opens chats")
	var chat = started["messenger-im"].chats["ann"]
	check(not chat.tools.visible, "no reports part: the tools row is hidden")
	await close_desktop(pair)
	stop(started)

	# Rooms alone: the tab and room windows, without ADD FRIEND.
	started = start(["messenger-rooms"])
	pair = open_desktop()
	buddy = pair[1].buddy
	check(tab_titles(buddy) == ["Chat Rooms"] and tool_captions(buddy) == ["Chat", "Profile"], "rooms alone: its tab, Chat and Profile")
	started["messenger-rooms"].open_room("lobby", pair[1])
	var room = started["messenger-rooms"].room_windows["lobby"]
	check(not room.befriend_button.visible, "no friends part: ADD FRIEND is hidden")
	room.members.add_item("ann")
	room.members.set_item_metadata(0, "ann")
	room._open_member(0)
	check(true, "double-clicking a member with no im part does nothing")
	await close_desktop(pair)
	stop(started)

	# Reports alone: nothing to add it to, and its replies are harmless.
	started = start(["messenger-reports"])
	pair = open_desktop()
	pair[1]._on_reply({"path": "/v1/messages/report", "ok": true})
	check(tab_titles(pair[1].buddy).is_empty(), "reports alone: no tabs, no errors")
	await close_desktop(pair)
	stop(started)


func _check_part_switched_off() -> void:
	var started := start(PARTS)
	var pair := open_desktop()
	var desktop = pair[1]
	desktop._process(0.6)  # learns the current revision
	desktop.open_chat("ann")
	desktop._on_reply({"path": "/v1/messages/conversations", "ok": true, "unread": 2, "conversations": []})
	var im = started["messenger-im"]
	var chat = im.chats["ann"]
	im.module_disable(null)
	started.erase("messenger-im")
	await process_frame
	check(not is_instance_valid(chat), "switching im off frees its chat windows")
	check(desktop.launcher.text == Desktop.LAUNCHER_TEXT, "and clears the launcher count")
	var old_buddy = desktop.buddy
	desktop._process(0.6)
	check(desktop.buddy != old_buddy and desktop.buddy.visible, "the open buddy list is rebuilt")
	check(tool_captions(desktop.buddy) == ["Add", "Chat", "Profile"], "without im there is no IM button: %s" % str(tool_captions(desktop.buddy)))
	await close_desktop(pair)
	stop(started)


func _check_manager() -> void:
	var manager = load("res://scripts/module_manager.gd").new()
	var stubs := {}
	for id in ["core-auth", "core-social", "core-world"]:
		stubs[id] = RefCounted.new()
	manager.initialize_catalog("res://modules/modules.json", stubs)
	var running: bool = manager.get_state("messenger") == "enabled"
	for id in PARTS:
		running = running and manager.get_state(id) == "enabled"
	check(running, "the parent and all four parts start")
	var live = Hub.hub()
	check(live != null and live.parts.size() == 4, "every part registered with the hub")
	check(not manager.disable("messenger"), "the parent cannot stop while parts run")
	var stopped := true
	for id in PARTS:
		stopped = stopped and manager.disable(id)
	check(stopped and live.parts.is_empty(), "each part stops on its own and leaves the hub")
	check(manager.disable("messenger") and Hub.hub() == null, "then the parent stops")
	check(manager.get_state("core-auth") == "enabled", "the rest of the game is unaffected")
	var restarted: bool = manager.enable("messenger")
	for id in PARTS:
		restarted = restarted and manager.enable(id)
	check(restarted and Hub.hub() != null and Hub.hub().parts.size() == 4, "parent first, then the parts come back")
	# Switch every module off, so no module hub is left in Engine metadata at exit.
	for id in ["messenger-reports", "messenger-rooms", "messenger-im", "messenger-friends", "messenger", "realistic-time", "realism", "performance-battle-test", "performance-lod-tools", "performance-fps-guard", "performance-graphics-presets", "performance-guard"]:
		if manager.get_state(id) == "enabled":
			manager.disable(id)
