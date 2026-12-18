extends RefCounted
## Public chat rooms, in the style of the old messenger lobbies: the parent of the chatrooms
## family. It owns the rooms and their members; its parts add moderation and history.
##
## Four official rooms always exist. Players can create their own; only the list of
## player rooms (id, name, topic, owner) is saved to disk. Messages and members live in
## memory and are lost when the server restarts.
## The parent owns, and enforces on its own (never the client):
##   - the room list, creating a player room, joining, leaving, speaking and reading;
##   - You must join a room to read or speak in it. You stay a member only while you
##     keep polling it (`member_ttl_seconds`); after that you are dropped silently.
##   - Messages and members you blocked, or who blocked you, are left out of your replies.
##   - Text with control characters or text-direction overrides is rejected, not cleaned.
##   - Limits per player: message length and speed, joins, polls, room creation, rooms
##     joined and rooms owned. Limits per room: members.
##   - Without the history part a room keeps only a short live buffer and a player sees only
##     the lines said since they joined.
##
## Parts list "chatrooms" under `requires` and reach the parent through the service
## "chatrooms.rooms" (this object). Each calls `register_part(id, part)` when it starts and
## `unregister_part(id)` when it stops. The parent asks the parts, and a part without one is skipped:
##   chatrooms_routes() -> {"METHOD /path": Callable(viewer, body_or_query, context, rooms)}
##   chatrooms_refuse_join(room, viewer) -> String   a reason to refuse a join, or ""
##   chatrooms_tidy()                                 before each request: forget what has expired
##   chatrooms_room_closed(id)                        a room was closed: forget what belongs to it
##   chatrooms_history() -> int                       how many lines a room keeps; 0 = no backlog
## Parts never call each other. A route whose part is off answers 404 like any unknown route.

const OFFICIAL := [
	{"id": "lobby", "name": "Lobby", "topic": "Say hello and meet other survivors."},
	{"id": "trading", "name": "Trading Post", "topic": "Buy, sell and swap. No scams."},
	{"id": "lfg", "name": "Looking For Group", "topic": "Find a party for raids and dungeons."},
	{"id": "foundry", "name": "Foundry City", "topic": "Talk about the city and its districts."},
]
const SERVICE := "chatrooms.rooms"
const MAX_NAME_CHARS := 32
const MIN_NAME_CHARS := 3
const MAX_TOPIC_CHARS := 120
const MAX_ROOMS_PER_OWNER := 3
const MAX_USER_ROOMS := 200
const MAX_MEMBERS := 100
const MAX_ROOMS_PER_PLAYER := 5
const PAGE_SIZE := 100
## Lines a room keeps when no part keeps history: enough for players who poll on time.
const LIVE_BUFFER := 100
const SAYS_PER_MINUTE := 15
const SAYS_PER_HOUR := 400
const CREATES_PER_DAY := 5
const JOINS_PER_MINUTE := 20
const POLLS_PER_MINUTE := 240

var max_message_chars := 300
## The configured history length (config "history"); the history part decides whether it is used.
var history := 200
var member_ttl_seconds := 45

var api
var _documents
var rooms: Dictionary = {}
## Registered parts as {id: object}, and the routes they serve.
var parts := {}
var _routes := {}
## Matches control characters and the invisible text-direction overrides used to spoof names.
var _forbidden_chars := RegEx.new()


## Reads the settings, creates the official rooms, restores saved player rooms and offers the
## "chatrooms.rooms" service. Returns a message instead of true when core.api, document storage
## or the saved list is unavailable.
func module_start(context: Dictionary) -> Variant:
	api = context["services"].get_service("core.api")
	if api == null:
		return "core.api is not available"
	_documents = context.get("documents")
	if _documents == null:
		return "document storage is not available"
	max_message_chars = clampi(int(context["config"].get("max_message_chars", 300)), 1, 1000)
	history = clampi(int(context["config"].get("history", 200)), 20, 2000)
	member_ttl_seconds = clampi(int(context["config"].get("member_ttl_seconds", 45)), 5, 600)
	_forbidden_chars.compile("[\\x01-\\x08\\x0B-\\x1F\\x7F\\x{202A}-\\x{202E}\\x{2066}-\\x{2069}]")
	rooms.clear()
	for room in OFFICIAL:
		rooms[room["id"]] = _new_room(room["id"], room["name"], room["topic"], "", true)
	var loaded: Dictionary = _documents.read_document("rooms", {"v": 1, "items": []})
	if not loaded.get("ok", false) or typeof(loaded["data"].get("items")) != TYPE_ARRAY:
		return "room list could not be read"
	for saved in loaded["data"]["items"]:
		_restore_saved_room(saved)
	context["services"].register("chatrooms", SERVICE, self)
	return true


## Forgets every room. Saved player rooms stay on disk. The parts have already stopped.
func module_stop(_context: Dictionary) -> void:
	rooms.clear()
	parts.clear()
	_routes.clear()


## A part joins: its routes become available.
func register_part(id: String, part: Object) -> void:
	parts[id] = part
	_rebuild_routes()


## A part leaves: its routes answer 404.
func unregister_part(id: String) -> void:
	if parts.erase(id):
		_rebuild_routes()


## Routes the /v1/rooms/* requests. Anything else is 404. Idle members are dropped and the
## parts forget what has expired first.
func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var path := endpoint.get_slice("?", 0)
	var query := endpoint.get_slice("?", 1) if endpoint.contains("?") else ""
	var viewer: String = context["viewer"]
	_drop_idle_members()
	for part in _parts_with("chatrooms_tidy"):
		part.chatrooms_tidy()
	if method == "GET":
		match path:
			"/v1/rooms/list": return _list(viewer)
			"/v1/rooms/messages": return _messages(viewer, query, context)
		if _routes.has("GET " + path):
			return _routes["GET " + path].call(viewer, query, context, self)
	elif method == "POST":
		match path:
			"/v1/rooms/create": return _create(viewer, body, context)
			"/v1/rooms/join": return _join(viewer, body, context)
			"/v1/rooms/leave": return _leave(viewer, body, context)
			"/v1/rooms/say": return _say(viewer, body, context)
		if _routes.has("POST " + path):
			return _routes["POST " + path].call(viewer, body, context, self)
	return fail(404, "Not found.")


# --- reading ----------------------------------------------------------------

## Every room with its member count, official rooms first, then by name. `joined` says whether the viewer is inside.
func _list(viewer: String) -> Dictionary:
	var rows: Array = []
	for id in rooms:
		var room: Dictionary = rooms[id]
		rows.append({
			"id": id, "name": room["name"], "topic": room["topic"], "official": room["official"],
			"owner": room["owner"], "members": room["members"].size(), "joined": room["members"].has(viewer),
		})
	rows.sort_custom(func(a, b): return [not a["official"], a["name"].to_lower()] < [not b["official"], b["name"].to_lower()])
	return {"code": 200, "body": {"ok": true, "rooms": rows}}


## Messages newer than `after` (at most PAGE_SIZE, the newest ones) and who is inside.
## Without the history part, lines said before the viewer joined are left out.
## Every successful poll also renews the viewer's membership.
func _messages(viewer: String, query: String, context: Dictionary) -> Dictionary:
	if not allow(context, "poll:" + viewer, POLLS_PER_MINUTE, 60):
		return fail(429, "You are refreshing too fast.")
	var room := room_of(query_value(query, "id"))
	if room.is_empty() or not room["members"].has(viewer):
		return fail(404, "Room not found.")
	room["members"][viewer] = Time.get_ticks_msec()
	var after := int(query_value(query, "after"))
	if not _keeps_history():
		after = maxi(after, int(room["since"].get(viewer, 1)) - 1)
	var fresh: Array = []
	for message in room["messages"]:
		if int(message["id"]) > after and not _hidden_from(message, viewer):
			fresh.append(message)
	if fresh.size() > PAGE_SIZE:
		fresh = fresh.slice(fresh.size() - PAGE_SIZE)
	var people: Array = []
	for name in room["members"]:
		if not api.is_blocked(viewer, name):
			people.append(name)
	people.sort()
	return {"code": 200, "body": {
		"ok": true, "room": summary(room), "messages": fresh, "members": people,
		"newest": room["next"] - 1,
	}}


# --- writing ----------------------------------------------------------------

## Creates a player room owned by the viewer, after checking the name, the topic, the daily limit and the room caps.
func _create(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var name := _clean_name(body.get("name"))
	if name.length() < MIN_NAME_CHARS or name.length() > MAX_NAME_CHARS:
		return fail(400, "A room name needs %d to %d characters." % [MIN_NAME_CHARS, MAX_NAME_CHARS])
	if is_forbidden_text(body.get("topic", "")):
		return fail(400, "That topic contains characters that are not allowed.")
	var topic := clean_text(body.get("topic", "")).left(MAX_TOPIC_CHARS)
	# The daily limit is counted only after the request is known to be valid.
	if not allow(context, "create:" + viewer, CREATES_PER_DAY, 86400):
		return fail(429, "You are creating rooms too fast. Try again tomorrow.")
	var owned := 0
	var user_rooms := 0
	for room in rooms.values():
		if room["name"].to_lower() == name.to_lower():
			return fail(409, "A room with that name already exists.")
		if not room["official"]:
			user_rooms += 1
			if room["owner"] == viewer:
				owned += 1
	if owned >= MAX_ROOMS_PER_OWNER:
		return fail(409, "You already own %d rooms. Close one first." % MAX_ROOMS_PER_OWNER)
	if user_rooms >= MAX_USER_ROOMS:
		return fail(503, "There are too many rooms right now.")
	var id := "u" + Crypto.new().generate_random_bytes(6).hex_encode()
	rooms[id] = _new_room(id, name, topic, viewer, false)
	if not save_rooms():
		rooms.erase(id)
		return fail(503, "Rooms are unavailable. Try again.")
	return {"code": 200, "body": {"ok": true, "room": summary(rooms[id])}}


## Adds the viewer to a room. Announces the arrival only when the viewer was not already inside.
func _join(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not allow(context, "join:" + viewer, JOINS_PER_MINUTE, 60):
		return fail(429, "You are joining rooms too fast.")
	var room := room_of(body.get("id"))
	if room.is_empty():
		return fail(404, "Room not found.")
	for part in _parts_with("chatrooms_refuse_join"):
		var reason: String = part.chatrooms_refuse_join(room, viewer)
		if reason != "":
			return fail(403, reason)
	if room["members"].has(viewer):
		room["members"][viewer] = Time.get_ticks_msec()
		return {"code": 200, "body": {"ok": true, "room": summary(room)}}
	if room["members"].size() >= MAX_MEMBERS:
		return fail(409, "This room is full.")
	var inside := 0
	for other in rooms.values():
		if other["members"].has(viewer):
			inside += 1
	if inside >= MAX_ROOMS_PER_PLAYER:
		return fail(409, "You are in %d rooms already. Leave one first." % MAX_ROOMS_PER_PLAYER)
	room["members"][viewer] = Time.get_ticks_msec()
	room["since"][viewer] = room["next"]
	announce(room, "%s joined." % viewer)
	return {"code": 200, "body": {"ok": true, "room": summary(room)}}


## Removes the viewer from a room and tells the others. Shares the join limit.
func _leave(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not allow(context, "join:" + viewer, JOINS_PER_MINUTE, 60):
		return fail(429, "You are leaving rooms too fast.")
	var room := room_of(body.get("id"))
	if room.is_empty() or not room["members"].has(viewer):
		return fail(404, "Room not found.")
	remove_member(room, viewer)
	announce(room, "%s left." % viewer)
	return {"code": 200, "body": {"ok": true}}


## Adds the viewer's message to a room they are inside. Also renews their membership.
func _say(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not allow(context, "say:" + viewer, SAYS_PER_MINUTE, 60) or not allow(context, "say-hour:" + viewer, SAYS_PER_HOUR, 3600):
		return fail(429, "You are talking too fast.")
	var room := room_of(body.get("id"))
	if room.is_empty() or not room["members"].has(viewer):
		return fail(404, "Room not found.")
	if is_forbidden_text(body.get("body")):
		return fail(400, "That message contains characters that are not allowed.")
	var text := clean_text(body.get("body"))
	if text.is_empty() or text.length() > max_message_chars:
		return fail(400, "A message needs 1 to %d characters." % max_message_chars)
	room["members"][viewer] = Time.get_ticks_msec()
	var message := _add_message(room, viewer, text, false)
	return {"code": 200, "body": {"ok": true, "message": message}}


# --- shared with the parts ----------------------------------------------------

## The public facts about a room, without its messages.
func summary(room: Dictionary) -> Dictionary:
	return {
		"id": room["id"], "name": room["name"], "topic": room["topic"], "official": room["official"],
		"owner": room["owner"], "members": room["members"].size(),
	}


## The room with this id, or an empty dictionary when the id is unknown or not text.
func room_of(id) -> Dictionary:
	if typeof(id) != TYPE_STRING or not rooms.has(id):
		return {}
	return rooms[id]


## Takes a player out of a room without a notice.
func remove_member(room: Dictionary, name: String) -> void:
	room["members"].erase(name)
	room["since"].erase(name)


## Removes a player room and tells the parts. False, with the room put back, when saving failed.
func close_room(room: Dictionary) -> bool:
	rooms.erase(room["id"])
	if not save_rooms():
		rooms[room["id"]] = room
		return false
	for part in _parts_with("chatrooms_room_closed"):
		part.chatrooms_room_closed(room["id"])
	return true


## Adds a system line (join, leave, topic, removal) to a room.
func announce(room: Dictionary, text: String) -> void:
	_add_message(room, "", text, true)


## True for the room's owner and for anyone with "content.moderate".
func may_manage(room: Dictionary, viewer: String, context: Dictionary) -> bool:
	return room["owner"] == viewer or "content.moderate" in context["permissions"]


## Counts one action against a per-player limit. `rate` comes from the router.
func allow(context: Dictionary, bucket: String, limit: int, window_seconds: int) -> bool:
	return context["rate"].call(bucket, limit, window_seconds)


## Trimmed text, or "" when the value is not text or holds forbidden characters.
func clean_text(value) -> String:
	if typeof(value) != TYPE_STRING:
		return ""
	var text: String = value.strip_edges()
	return "" if _forbidden_chars.search(text) != null else text


## True when the value is not text or holds forbidden characters. Empty text is allowed.
func is_forbidden_text(value) -> bool:
	if typeof(value) != TYPE_STRING:
		return true
	return _forbidden_chars.search(value.strip_edges()) != null


## The decoded value of `key` in a "a=1&b=2" query string, or "" when it is absent.
func query_value(query: String, key: String) -> String:
	for pair in query.split("&"):
		if pair.get_slice("=", 0) == key:
			return pair.get_slice("=", 1).uri_decode()
	return ""


## Writes the player rooms (not official ones, not messages) to the "rooms" document.
func save_rooms() -> bool:
	var items: Array = []
	for room in rooms.values():
		if not room["official"]:
			items.append({"id": room["id"], "name": room["name"], "topic": room["topic"], "owner": room["owner"]})
	return _documents.write_document("rooms", {"v": 1, "items": items})


## An error reply in the shape the router expects.
func fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}


# --- private ------------------------------------------------------------------

## A room record with no messages or members. `since` holds the first line id each member may read.
func _new_room(id: String, name: String, topic: String, owner: String, official: bool) -> Dictionary:
	return {
		"id": id, "name": name, "topic": topic, "owner": owner, "official": official,
		"messages": [], "next": 1, "members": {}, "since": {},
	}


## Appends a message with the next id and trims the oldest ones beyond what the room keeps.
func _add_message(room: Dictionary, from: String, text: String, system: bool) -> Dictionary:
	var message := {
		"id": room["next"], "from": from, "body": text, "at": Time.get_unix_time_from_system(),
		"system": system, "deleted": false,
	}
	room["next"] += 1
	room["messages"].append(message)
	var keep := _kept_lines()
	while room["messages"].size() > keep:
		room["messages"].pop_front()
	return message


## How many lines a room keeps: what the history part asks for, or LIVE_BUFFER without it.
func _kept_lines() -> int:
	var keep := 0
	for part in _parts_with("chatrooms_history"):
		keep = maxi(keep, int(part.chatrooms_history()))
	return keep if keep > 0 else LIVE_BUFFER


## True when a part keeps a backlog that players see when they join.
func _keeps_history() -> bool:
	for part in _parts_with("chatrooms_history"):
		if int(part.chatrooms_history()) > 0:
			return true
	return false


## True for another player's message when the viewer and the author have blocked each other. System lines are never hidden.
func _hidden_from(message: Dictionary, viewer: String) -> bool:
	return not message["system"] and message["from"] != viewer and api.is_blocked(viewer, message["from"])


## Players who have not polled for `member_ttl_seconds` are no longer inside.
func _drop_idle_members() -> void:
	var cutoff := Time.get_ticks_msec() - member_ttl_seconds * 1000
	for room in rooms.values():
		for name in room["members"].keys():
			if int(room["members"][name]) < cutoff:
				remove_member(room, name)


## Re-creates one player room from the saved list. Entries that are malformed, or whose
## id would replace an existing room (such as an official one), are skipped.
func _restore_saved_room(saved) -> void:
	if typeof(saved) != TYPE_DICTIONARY or typeof(saved.get("id")) != TYPE_STRING or typeof(saved.get("name")) != TYPE_STRING:
		return
	var id: String = saved["id"]
	if rooms.has(id):
		return
	var topic := str(saved.get("topic", "")) if typeof(saved.get("topic", "")) == TYPE_STRING else ""
	var owner := str(saved.get("owner", "")) if typeof(saved.get("owner", "")) == TYPE_STRING else ""
	rooms[id] = _new_room(id, saved["name"].left(MAX_NAME_CHARS), topic.left(MAX_TOPIC_CHARS), owner, false)


## A room name with single spaces, or "" when it is not text or holds forbidden characters.
func _clean_name(value) -> String:
	var text := clean_text(value)
	while text.contains("  "):
		text = text.replace("  ", " ")
	return text


## The registered parts that have `method`, in the order they registered.
func _parts_with(method: String) -> Array:
	var found: Array = []
	for id in parts:
		if parts[id].has_method(method):
			found.append(parts[id])
	return found


## Collects the parts' routes. The parent's own routes cannot be taken over.
func _rebuild_routes() -> void:
	_routes.clear()
	for id in parts:
		if parts[id].has_method("chatrooms_routes"):
			var offered: Dictionary = parts[id].chatrooms_routes()
			for key in offered:
				if not _routes.has(key):
					_routes[key] = offered[key]
