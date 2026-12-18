extends SceneTree
## The chat rooms family: the parent works alone, each part works with only the parent, a part
## without its parent does nothing, and the module host starts the parts after the parent and
## refuses to stop it while they run.
## Run: AUTH_TEST_DIR=<empty dir> godot --headless --path godot/server --script tests/chatrooms_family_test.gd

const Services = preload("res://modkit/services.gd")
const PARENT := "res://modules/chatrooms/manifest.json"
const MODERATION := "res://modules/chatrooms/moderation/manifest.json"
const HISTORY := "res://modules/chatrooms/history/manifest.json"

var failures := 0


class FakeApi extends RefCounted:
	func is_blocked(_first: String, _second: String) -> bool:
		return false
	func resolve_user(lookup: String) -> String:
		return lookup


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func ctx(viewer: String) -> Dictionary:
	return {"viewer": viewer, "permissions": [], "rate": func(_b, _l, _w): return true}


## A fresh module host over its own folder, loading only the given manifests.
func start_service(directory: String, manifests: Array):
	DirAccess.make_dir_recursive_absolute(directory)
	var catalog := directory.path_join("catalog.json")
	var file := FileAccess.open(catalog, FileAccess.WRITE)
	file.store_string(JSON.stringify(manifests))
	file.close()
	OS.set_environment("HTTP_MODULE_CATALOG", catalog)
	var service = load("res://module_service.gd").new()
	service.core_services["core.api"] = FakeApi.new()
	service.start(directory)
	return service


func rooms_call(service, method: String, path: String, body: Dictionary, viewer: String) -> Dictionary:
	return service.handle("chatrooms", method, path, body, ctx(viewer))


func lines(service, room: String, viewer: String) -> Array:
	return rooms_call(service, "GET", "/v1/rooms/messages?id=%s&after=0" % room, {}, viewer).body.get("messages", []).map(func(m): return str(m.body))


func _initialize() -> void:
	var directory := OS.get_environment("AUTH_TEST_DIR")
	if directory.is_empty():
		printerr("AUTH_TEST_DIR required")
		quit(1)
		return

	# A part whose parent is missing does nothing and does not fail.
	for path in ["res://modules/chatrooms/moderation/server.gd", "res://modules/chatrooms/history/server.gd"]:
		var orphan = load(path).new()
		check(orphan.module_start({"services": Services.new()}) == true, "%s without its parent starts quietly" % path.get_base_dir().get_file())
		orphan.module_stop({})

	# The parent alone: rooms, joining and talking work; management routes are 404; no backlog.
	var alone = start_service(directory.path_join("alone"), [PARENT])
	check(alone.host.is_enabled("chatrooms"), "the parent starts alone")
	var den: String = rooms_call(alone, "POST", "/v1/rooms/create", {"name": "Den"}, "alice").body.room.id
	rooms_call(alone, "POST", "/v1/rooms/join", {"id": "lobby"}, "alice")
	rooms_call(alone, "POST", "/v1/rooms/say", {"id": "lobby", "body": "before bob"}, "alice")
	rooms_call(alone, "POST", "/v1/rooms/join", {"id": "lobby"}, "bob")
	rooms_call(alone, "POST", "/v1/rooms/say", {"id": "lobby", "body": "after bob"}, "alice")
	var bob_sees := lines(alone, "lobby", "bob")
	check(bob_sees == ["bob joined.", "after bob"], "without history a newcomer sees only what came after: %s" % str(bob_sees))
	check(lines(alone, "lobby", "alice").has("before bob"), "the speaker still sees their earlier line")
	for path in ["/v1/rooms/topic", "/v1/rooms/kick", "/v1/rooms/close", "/v1/rooms/delete_message"]:
		check(rooms_call(alone, "POST", path, {"id": den, "user_id": "bob", "topic": "x"}, "alice").code == 404, "no moderation part: %s is 404" % path)
	for i in 150:
		rooms_call(alone, "POST", "/v1/rooms/say", {"id": "lobby", "body": "line %d" % i}, "alice")
	var room: Dictionary = alone.host.services.get_service("chatrooms.rooms").rooms["lobby"]
	check(room.messages.size() == 100, "without history a room keeps a short live buffer: %d" % room.messages.size())

	# Moderation with only the parent: removal bans; no backlog still.
	var moderated = start_service(directory.path_join("moderation"), [PARENT, MODERATION])
	var cave: String = rooms_call(moderated, "POST", "/v1/rooms/create", {"name": "Cave"}, "alice").body.room.id
	rooms_call(moderated, "POST", "/v1/rooms/join", {"id": cave}, "alice")
	rooms_call(moderated, "POST", "/v1/rooms/join", {"id": cave}, "bob")
	check(rooms_call(moderated, "POST", "/v1/rooms/kick", {"id": cave, "user_id": "bob"}, "alice").code == 200, "moderation: the owner removes a member")
	check(rooms_call(moderated, "POST", "/v1/rooms/join", {"id": cave}, "bob").code == 403, "moderation: the ban holds")
	moderated.set_enabled("chatrooms-moderation", false)
	check(rooms_call(moderated, "POST", "/v1/rooms/join", {"id": cave}, "bob").code == 200, "moderation switched off: nobody is kept out")
	check(rooms_call(moderated, "POST", "/v1/rooms/close", {"id": cave}, "alice").code == 404, "moderation switched off: closing is 404")

	# History with only the parent: the backlog and the configured length.
	var remembered = start_service(directory.path_join("history"), [PARENT, HISTORY])
	rooms_call(remembered, "POST", "/v1/rooms/join", {"id": "lobby"}, "alice")
	rooms_call(remembered, "POST", "/v1/rooms/say", {"id": "lobby", "body": "before bob"}, "alice")
	rooms_call(remembered, "POST", "/v1/rooms/join", {"id": "lobby"}, "bob")
	check(lines(remembered, "lobby", "bob").has("before bob"), "history: a newcomer sees the backlog")
	for i in 250:
		rooms_call(remembered, "POST", "/v1/rooms/say", {"id": "lobby", "body": "line %d" % i}, "alice")
	var kept: Dictionary = remembered.host.services.get_service("chatrooms.rooms").rooms["lobby"]
	check(kept.messages.size() == 200, "history: a room keeps the configured 200 lines: %d" % kept.messages.size())

	# The module host: parts start after the parent and must stop before it.
	var full = start_service(directory.path_join("full"), [PARENT, MODERATION, HISTORY])
	var rooms = full.host.services.get_service("chatrooms.rooms")
	check(full.host.is_enabled("chatrooms-moderation") and full.host.is_enabled("chatrooms-history") and rooms.parts.size() == 2, "both parts start and register")
	full.set_enabled("chatrooms", false)
	check(not full.host.is_enabled("chatrooms-moderation") or full.host.is_enabled("chatrooms"), "the parent never stops while leaving its parts running")
	full.set_enabled("chatrooms-moderation", false)
	full.set_enabled("chatrooms-history", false)
	check(rooms.parts.is_empty(), "each part leaves the parent when stopped")
	OS.set_environment("HTTP_MODULE_CATALOG", "")
	print("Chat rooms family: %d failures" % failures)
	quit(0 if failures == 0 else 1)
