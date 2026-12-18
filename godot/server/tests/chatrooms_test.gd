extends SceneTree
## Chat rooms through the module host, the way the server runs them: the room list, creating,
## joining, speaking, reading with blocks, the backlog a newcomer sees, topic, removal and its ban,
## moderator deletion, closing, the limits on text, and player rooms surviving a restart.
## Every chatrooms manifest in the catalog folder is loaded (the parent and any parts).
## Run: AUTH_TEST_DIR=<empty dir> godot --headless --path godot/server --script tests/chatrooms_test.gd

const MANIFESTS := [
	"res://modules/chatrooms/manifest.json",
	"res://modules/chatrooms/moderation/manifest.json",
	"res://modules/chatrooms/history/manifest.json",
]

var failures := 0


## Blocks and account names, standing in for core.api.
class FakeApi extends RefCounted:
	var blocked: Array = [["alice", "dave"]]
	func is_blocked(first: String, second: String) -> bool:
		return [first, second] in blocked or [second, first] in blocked
	func resolve_user(lookup: String) -> String:
		return lookup if lookup in ["alice", "bob", "carl", "dave", "erin"] else ""


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func ctx(viewer: String, moderator := false) -> Dictionary:
	return {"viewer": viewer, "permissions": ["content.moderate"] if moderator else [], "rate": func(_b, _l, _w): return true}


func start_service(directory: String):
	var paths: Array = []
	for path in MANIFESTS:
		if FileAccess.file_exists(path):
			paths.append(path)
	DirAccess.make_dir_recursive_absolute(directory)
	var catalog := directory.path_join("catalog.json")
	var file := FileAccess.open(catalog, FileAccess.WRITE)
	file.store_string(JSON.stringify(paths))
	file.close()
	OS.set_environment("HTTP_MODULE_CATALOG", catalog)
	var service = load("res://module_service.gd").new()
	service.core_services["core.api"] = FakeApi.new()
	service.start(directory)
	return service


func call_rooms(service, method: String, path: String, body: Dictionary, context: Dictionary) -> Dictionary:
	return service.handle("chatrooms", method, path, body, context)


func texts(reply: Dictionary) -> Array:
	return reply.body.get("messages", []).map(func(m): return str(m.body))


func _initialize() -> void:
	var directory := OS.get_environment("AUTH_TEST_DIR")
	if directory.is_empty():
		printerr("AUTH_TEST_DIR required")
		quit(1)
		return
	var service = start_service(directory)
	check(service.host.is_enabled("chatrooms"), "chat rooms start: %s" % str(service.admin_report()))
	var list: Dictionary = call_rooms(service, "GET", "/v1/rooms/list", {}, ctx("alice"))
	check(list.body.rooms.size() == 4 and list.body.rooms[0].official, "four official rooms")

	# Creating rooms.
	var made: Dictionary = call_rooms(service, "POST", "/v1/rooms/create", {"name": "The  Den", "topic": "cosy"}, ctx("alice"))
	check(made.code == 200 and made.body.room.name == "The Den", "a player room is created with tidy spaces")
	var den: String = made.body.room.id
	check(call_rooms(service, "POST", "/v1/rooms/create", {"name": "the den"}, ctx("bob")).code == 409, "names are unique")
	check(call_rooms(service, "POST", "/v1/rooms/create", {"name": "ab"}, ctx("bob")).code == 400, "names need three characters")
	check(call_rooms(service, "POST", "/v1/rooms/create", {"name": "Cave"}, ctx("bob")).code == 200, "another room")

	# Joining, speaking and reading.
	check(call_rooms(service, "POST", "/v1/rooms/say", {"id": "lobby", "body": "early"}, ctx("alice")).code == 404, "you must join to speak")
	check(call_rooms(service, "POST", "/v1/rooms/join", {"id": "lobby"}, ctx("alice")).code == 200, "alice joins")
	check(call_rooms(service, "POST", "/v1/rooms/join", {"id": "lobby"}, ctx("bob")).code == 200, "bob joins")
	check(call_rooms(service, "POST", "/v1/rooms/say", {"id": "lobby", "body": "hi all"}, ctx("alice")).code == 200, "alice speaks")
	check(call_rooms(service, "POST", "/v1/rooms/say", {"id": "lobby", "body": "bad\u202Etext"}, ctx("alice")).code == 400, "direction overrides are refused")
	check(call_rooms(service, "POST", "/v1/rooms/say", {"id": "lobby", "body": "x".repeat(301)}, ctx("alice")).code == 400, "messages have a length limit")
	var bob_reads: Dictionary = call_rooms(service, "GET", "/v1/rooms/messages?id=lobby&after=0", {}, ctx("bob"))
	check(texts(bob_reads).has("hi all") and bob_reads.body.members == ["alice", "bob"], "bob reads the line and sees both: %s" % str(bob_reads.body))

	# A newcomer sees the backlog; blocked players are left out both ways.
	call_rooms(service, "POST", "/v1/rooms/join", {"id": "lobby"}, ctx("carl"))
	check(texts(call_rooms(service, "GET", "/v1/rooms/messages?id=lobby&after=0", {}, ctx("carl"))).has("hi all"), "a newcomer sees what was said before")
	call_rooms(service, "POST", "/v1/rooms/join", {"id": "lobby"}, ctx("dave"))
	var dave_reads: Dictionary = call_rooms(service, "GET", "/v1/rooms/messages?id=lobby&after=0", {}, ctx("dave"))
	check(not texts(dave_reads).has("hi all") and not "alice" in dave_reads.body.members, "blocked players are hidden")
	check(call_rooms(service, "GET", "/v1/rooms/messages?id=lfg&after=0", {}, ctx("bob")).code == 404, "you must join to read")

	# Topic, removal and its ban.
	call_rooms(service, "POST", "/v1/rooms/join", {"id": den}, ctx("alice"))
	call_rooms(service, "POST", "/v1/rooms/join", {"id": den}, ctx("bob"))
	check(call_rooms(service, "POST", "/v1/rooms/topic", {"id": den, "topic": "new"}, ctx("bob")).code == 403, "only the owner changes the topic")
	var topic: Dictionary = call_rooms(service, "POST", "/v1/rooms/topic", {"id": den, "topic": "new topic"}, ctx("alice"))
	check(topic.code == 200 and topic.body.room.topic == "new topic", "the owner changes the topic")
	check(call_rooms(service, "POST", "/v1/rooms/kick", {"id": den, "user_id": "alice"}, ctx("bob")).code == 403, "a member cannot remove the owner")
	check(call_rooms(service, "POST", "/v1/rooms/kick", {"id": den, "user_id": "bob"}, ctx("alice")).code == 200, "the owner removes bob")
	check(call_rooms(service, "POST", "/v1/rooms/join", {"id": den}, ctx("bob")).code == 403, "a removed player cannot rejoin yet")
	var den_lines: Array = texts(call_rooms(service, "GET", "/v1/rooms/messages?id=%s&after=0" % den, {}, ctx("alice")))
	check(den_lines.has("bob was removed by alice.") and den_lines.has("alice changed the topic."), "removal and topic are announced: %s" % str(den_lines))

	# Moderator deletion.
	var lobby: Dictionary = call_rooms(service, "GET", "/v1/rooms/messages?id=lobby&after=0", {}, ctx("bob"))
	var line_id: int = -1
	for message in lobby.body.messages:
		if message.body == "hi all":
			line_id = int(message.id)
	check(call_rooms(service, "POST", "/v1/rooms/delete_message", {"id": "lobby", "message_id": line_id}, ctx("bob")).code == 403, "only moderators delete messages")
	check(call_rooms(service, "POST", "/v1/rooms/delete_message", {"id": "lobby", "message_id": line_id}, ctx("erin", true)).code == 200, "a moderator deletes a message")
	check(not texts(call_rooms(service, "GET", "/v1/rooms/messages?id=lobby&after=0", {}, ctx("bob"))).has("hi all"), "the deleted line is blank")

	# Leaving and closing.
	check(call_rooms(service, "POST", "/v1/rooms/leave", {"id": "lobby"}, ctx("carl")).code == 200, "carl leaves")
	check(call_rooms(service, "POST", "/v1/rooms/close", {"id": "lobby"}, ctx("erin", true)).code == 404, "official rooms cannot be closed")
	check(call_rooms(service, "POST", "/v1/rooms/close", {"id": den}, ctx("bob")).code == 403, "only the owner closes a room")
	check(call_rooms(service, "POST", "/v1/rooms/close", {"id": den}, ctx("alice")).code == 200, "the owner closes the room")
	check(call_rooms(service, "GET", "/v1/rooms/list", {}, ctx("alice")).body.rooms.size() == 5, "the closed room is gone")

	# Player rooms survive a restart; messages and members do not.
	var again = start_service(directory)
	var names: Array = call_rooms(again, "GET", "/v1/rooms/list", {}, ctx("alice")).body.rooms.map(func(r): return r.name)
	check(names.has("Cave") and not names.has("The Den") and names.size() == 5, "player rooms are restored: %s" % str(names))
	OS.set_environment("HTTP_MODULE_CATALOG", "")
	print("Chat rooms: %d failures" % failures)
	quit(0 if failures == 0 else 1)
