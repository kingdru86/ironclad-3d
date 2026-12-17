extends RefCounted
## Public chat rooms, in the style of the old messenger lobbies.
##
## A few official rooms always exist; players can create their own (kept on disk).
## Messages and who is inside live only in memory: a room is a place, not an archive.
## Rules, all enforced here:
##   - You must join a room to read or speak in it, and you stay a member only while you keep polling.
##   - Messages from players you blocked (or who blocked you) never reach you.
##   - Owners can set the topic, kick and close their room. Moderators can do the same anywhere,
##     and can delete single messages.
##   - Limits keep rooms from being flooded: message length, speed, rooms per owner, members per room.

const OFFICIAL := [
	{"id": "lobby", "name": "Lobby", "topic": "Say hello and meet other survivors."},
	{"id": "trading", "name": "Trading Post", "topic": "Buy, sell and swap. No scams."},
	{"id": "lfg", "name": "Looking For Group", "topic": "Find a party for raids and dungeons."},
	{"id": "foundry", "name": "Foundry City", "topic": "Talk about the city and its districts."},
]
const MAX_NAME_CHARS := 32
const MIN_NAME_CHARS := 3
const MAX_TOPIC_CHARS := 120
const MAX_ROOMS_PER_OWNER := 3
const MAX_USER_ROOMS := 200
const MAX_MEMBERS := 100
const MAX_ROOMS_PER_PLAYER := 5
const KICK_SECONDS := 600
const PAGE_SIZE := 100
const SAYS_PER_MINUTE := 15
const SAYS_PER_HOUR := 400
const CREATES_PER_DAY := 5

var max_message_chars := 300
var history := 200
var member_ttl_seconds := 45

var _api
var _documents
var _rooms: Dictionary = {}
var _control_chars := RegEx.new()


func module_start(context: Dictionary) -> Variant:
	_api = context["services"].get_service("core.api")
	if _api == null:
		return "core.api is not available"
	_documents = context.get("documents")
	if _documents == null:
		return "document storage is not available"
	max_message_chars = clampi(int(context["config"].get("max_message_chars", 300)), 1, 1000)
	history = clampi(int(context["config"].get("history", 200)), 20, 2000)
	member_ttl_seconds = clampi(int(context["config"].get("member_ttl_seconds", 45)), 5, 600)
	_control_chars.compile("[\\x01-\\x08\\x0B-\\x1F\\x7F]")
	_rooms.clear()
	for room in OFFICIAL:
		_rooms[room["id"]] = _new_room(room["id"], room["name"], room["topic"], "", true)
	var loaded: Dictionary = _documents.read_document("rooms", {"v": 1, "items": []})
	if not loaded.get("ok", false) or typeof(loaded["data"].get("items")) != TYPE_ARRAY:
		return "room list could not be read"
	for saved in loaded["data"]["items"]:
		if typeof(saved) == TYPE_DICTIONARY and saved.has("id") and saved.has("name"):
			_rooms[str(saved["id"])] = _new_room(str(saved["id"]), str(saved["name"]), str(saved.get("topic", "")), str(saved.get("owner", "")), false)
	return true


func module_stop(_context: Dictionary) -> void:
	_rooms.clear()


func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var path := endpoint.get_slice("?", 0)
	var query := endpoint.get_slice("?", 1) if endpoint.contains("?") else ""
	var viewer: String = context["viewer"]
	_drop_idle_members()
	if method == "GET":
		match path:
			"/v1/rooms/list": return _list(viewer)
			"/v1/rooms/messages": return _messages(viewer, query)
	elif method == "POST":
		match path:
			"/v1/rooms/create": return _create(viewer, body, context)
			"/v1/rooms/join": return _join(viewer, body)
			"/v1/rooms/leave": return _leave(viewer, body)
			"/v1/rooms/say": return _say(viewer, body, context)
			"/v1/rooms/topic": return _set_topic(viewer, body, context)
			"/v1/rooms/kick": return _kick(viewer, body, context)
			"/v1/rooms/close": return _close(viewer, body, context)
			"/v1/rooms/delete_message": return _delete_message(viewer, body, context)
	return _fail(404, "Not found.")


# --- reading ----------------------------------------------------------------

func _list(viewer: String) -> Dictionary:
	var rows: Array = []
	for id in _rooms:
		var room: Dictionary = _rooms[id]
		rows.append({
			"id": id, "name": room["name"], "topic": room["topic"], "official": room["official"],
			"owner": room["owner"], "members": room["members"].size(), "joined": room["members"].has(viewer),
		})
	rows.sort_custom(func(a, b): return [not a["official"], a["name"].to_lower()] < [not b["official"], b["name"].to_lower()])
	return {"code": 200, "body": {"ok": true, "rooms": rows}}


## New messages since `after`, plus who is inside. Polling also keeps you a member.
func _messages(viewer: String, query: String) -> Dictionary:
	var room := _room_of(_query_value(query, "id"))
	if room.is_empty() or not room["members"].has(viewer):
		return _fail(404, "Room not found.")
	room["members"][viewer] = Time.get_ticks_msec()
	var after := int(_query_value(query, "after"))
	var fresh: Array = []
	for message in room["messages"]:
		if int(message["id"]) > after and not _hidden_from(message, viewer):
			fresh.append(message)
	if fresh.size() > PAGE_SIZE:
		fresh = fresh.slice(fresh.size() - PAGE_SIZE)
	var people: Array = []
	for name in room["members"]:
		if not _api.is_blocked(viewer, name):
			people.append(name)
	people.sort()
	return {"code": 200, "body": {
		"ok": true, "room": _summary(room), "messages": fresh, "members": people,
		"newest": room["next"] - 1,
	}}


# --- writing ----------------------------------------------------------------

func _create(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var name := _clean_name(body.get("name"))
	if name.length() < MIN_NAME_CHARS or name.length() > MAX_NAME_CHARS:
		return _fail(400, "A room name needs %d to %d characters." % [MIN_NAME_CHARS, MAX_NAME_CHARS])
	var topic := _clean_text(body.get("topic", "")).left(MAX_TOPIC_CHARS)
	if not context["rate"].call("create:" + viewer, CREATES_PER_DAY, 86400):
		return _fail(429, "You are creating rooms too fast. Try again tomorrow.")
	var owned := 0
	var user_rooms := 0
	for room in _rooms.values():
		if room["name"].to_lower() == name.to_lower():
			return _fail(409, "A room with that name already exists.")
		if not room["official"]:
			user_rooms += 1
			if room["owner"] == viewer:
				owned += 1
	if owned >= MAX_ROOMS_PER_OWNER:
		return _fail(409, "You already own %d rooms. Close one first." % MAX_ROOMS_PER_OWNER)
	if user_rooms >= MAX_USER_ROOMS:
		return _fail(503, "There are too many rooms right now.")
	var id := "u" + Crypto.new().generate_random_bytes(6).hex_encode()
	_rooms[id] = _new_room(id, name, topic, viewer, false)
	if not _save_rooms():
		_rooms.erase(id)
		return _fail(503, "Rooms are unavailable. Try again.")
	return {"code": 200, "body": {"ok": true, "room": _summary(_rooms[id])}}


func _join(viewer: String, body: Dictionary) -> Dictionary:
	var room := _room_of(body.get("id"))
	if room.is_empty():
		return _fail(404, "Room not found.")
	if _kicked(room, viewer):
		return _fail(403, "You were removed from this room. Try again later.")
	if room["members"].has(viewer):
		room["members"][viewer] = Time.get_ticks_msec()
		return {"code": 200, "body": {"ok": true, "room": _summary(room)}}
	if room["members"].size() >= MAX_MEMBERS:
		return _fail(409, "This room is full.")
	var inside := 0
	for other in _rooms.values():
		if other["members"].has(viewer):
			inside += 1
	if inside >= MAX_ROOMS_PER_PLAYER:
		return _fail(409, "You are in %d rooms already. Leave one first." % MAX_ROOMS_PER_PLAYER)
	room["members"][viewer] = Time.get_ticks_msec()
	_announce(room, "%s joined." % viewer)
	return {"code": 200, "body": {"ok": true, "room": _summary(room)}}


func _leave(viewer: String, body: Dictionary) -> Dictionary:
	var room := _room_of(body.get("id"))
	if room.is_empty() or not room["members"].has(viewer):
		return _fail(404, "Room not found.")
	room["members"].erase(viewer)
	_announce(room, "%s left." % viewer)
	return {"code": 200, "body": {"ok": true}}


func _say(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not context["rate"].call("say:" + viewer, SAYS_PER_MINUTE, 60) or not context["rate"].call("say-hour:" + viewer, SAYS_PER_HOUR, 3600):
		return _fail(429, "You are talking too fast.")
	var room := _room_of(body.get("id"))
	if room.is_empty() or not room["members"].has(viewer):
		return _fail(404, "Room not found.")
	var text := _clean_text(body.get("body"))
	if text.is_empty() or text.length() > max_message_chars:
		return _fail(400, "A message needs 1 to %d characters." % max_message_chars)
	room["members"][viewer] = Time.get_ticks_msec()
	var message := _add_message(room, viewer, text, false)
	return {"code": 200, "body": {"ok": true, "message": message}}


func _set_topic(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var room := _room_of(body.get("id"))
	if room.is_empty() or not room["members"].has(viewer):
		return _fail(404, "Room not found.")
	if not _may_manage(room, viewer, context):
		return _fail(403, "Only the room owner or a moderator can do that.")
	var topic := _clean_text(body.get("topic", "")).left(MAX_TOPIC_CHARS)
	room["topic"] = topic
	_announce(room, "%s changed the topic." % viewer)
	if not room["official"]:
		_save_rooms()
	return {"code": 200, "body": {"ok": true, "room": _summary(room)}}


func _kick(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var room := _room_of(body.get("id"))
	if room.is_empty() or not room["members"].has(viewer):
		return _fail(404, "Room not found.")
	if not _may_manage(room, viewer, context):
		return _fail(403, "Only the room owner or a moderator can do that.")
	var target: String = _api.resolve_user(body.get("user_id") if typeof(body.get("user_id")) == TYPE_STRING else "")
	if target == "" or target == viewer or target == room["owner"] or not room["members"].has(target):
		return _fail(404, "Player not found.")
	room["members"].erase(target)
	room["banned"][target] = Time.get_ticks_msec() + KICK_SECONDS * 1000
	_announce(room, "%s was removed by %s." % [target, viewer])
	return {"code": 200, "body": {"ok": true}}


func _close(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var room := _room_of(body.get("id"))
	if room.is_empty() or room["official"]:
		return _fail(404, "Room not found.")
	if not _may_manage(room, viewer, context):
		return _fail(403, "Only the room owner or a moderator can do that.")
	_rooms.erase(room["id"])
	if not _save_rooms():
		_rooms[room["id"]] = room
		return _fail(503, "Rooms are unavailable. Try again.")
	return {"code": 200, "body": {"ok": true}}


func _delete_message(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if "content.moderate" not in context["permissions"]:
		return _fail(403, "You do not have permission to do that.")
	var room := _room_of(body.get("id"))
	if room.is_empty():
		return _fail(404, "Room not found.")
	var wanted = body.get("message_id")
	if typeof(wanted) != TYPE_INT and typeof(wanted) != TYPE_FLOAT:
		return _fail(404, "Message not found.")
	for message in room["messages"]:
		if int(message["id"]) == int(wanted) and not message["system"]:
			message["body"] = ""
			message["deleted"] = true
			return {"code": 200, "body": {"ok": true}}
	return _fail(404, "Message not found.")


# --- helpers ----------------------------------------------------------------

func _new_room(id: String, name: String, topic: String, owner: String, official: bool) -> Dictionary:
	return {
		"id": id, "name": name, "topic": topic, "owner": owner, "official": official,
		"messages": [], "next": 1, "members": {}, "banned": {},
	}


func _summary(room: Dictionary) -> Dictionary:
	return {
		"id": room["id"], "name": room["name"], "topic": room["topic"], "official": room["official"],
		"owner": room["owner"], "members": room["members"].size(),
	}


func _room_of(id) -> Dictionary:
	if typeof(id) != TYPE_STRING or not _rooms.has(id):
		return {}
	return _rooms[id]


func _add_message(room: Dictionary, from: String, text: String, system: bool) -> Dictionary:
	var message := {
		"id": room["next"], "from": from, "body": text, "at": Time.get_unix_time_from_system(),
		"system": system, "deleted": false,
	}
	room["next"] += 1
	room["messages"].append(message)
	while room["messages"].size() > history:
		room["messages"].pop_front()
	return message


func _announce(room: Dictionary, text: String) -> void:
	_add_message(room, "", text, true)


func _hidden_from(message: Dictionary, viewer: String) -> bool:
	return not message["system"] and message["from"] != viewer and _api.is_blocked(viewer, message["from"])


func _may_manage(room: Dictionary, viewer: String, context: Dictionary) -> bool:
	return room["owner"] == viewer or "content.moderate" in context["permissions"]


func _kicked(room: Dictionary, viewer: String) -> bool:
	if not room["banned"].has(viewer):
		return false
	if Time.get_ticks_msec() >= int(room["banned"][viewer]):
		room["banned"].erase(viewer)
		return false
	return true


func _drop_idle_members() -> void:
	var cutoff := Time.get_ticks_msec() - member_ttl_seconds * 1000
	for room in _rooms.values():
		for name in room["members"].keys():
			if int(room["members"][name]) < cutoff:
				room["members"].erase(name)


## A room name with single spaces and no control characters, or "" when unusable.
func _clean_name(value) -> String:
	var text := _clean_text(value)
	while text.contains("  "):
		text = text.replace("  ", " ")
	return text


func _clean_text(value) -> String:
	if typeof(value) != TYPE_STRING:
		return ""
	var text: String = value.strip_edges()
	return "" if _control_chars.search(text) != null else text


func _query_value(query: String, key: String) -> String:
	for pair in query.split("&"):
		if pair.get_slice("=", 0) == key:
			return pair.get_slice("=", 1).uri_decode()
	return ""


func _save_rooms() -> bool:
	var items: Array = []
	for room in _rooms.values():
		if not room["official"]:
			items.append({"id": room["id"], "name": room["name"], "topic": room["topic"], "owner": room["owner"]})
	return _documents.write_document("rooms", {"v": 1, "items": items})


func _fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}
