extends RefCounted
## Public chat rooms, in the style of the old messenger lobbies.
##
## Four official rooms always exist. Players can create their own; only the list of
## player rooms (id, name, topic, owner) is saved to disk. Messages, members and kick
## bans live in memory and are lost when the server restarts.
## Rules, all enforced here and never by the client:
##   - You must join a room to read or speak in it. You stay a member only while you
##     keep polling it (`member_ttl_seconds`); after that you are dropped silently.
##   - Messages and members you blocked, or who blocked you, are left out of your replies.
##   - The room owner, or anyone with "content.moderate", can change the topic, remove
##     a member and close a player room. Only "content.moderate" can delete a message.
##   - A removed member cannot rejoin for KICK_SECONDS.
##   - Room text is one line. Text holding a control character (line breaks and tabs
##     included) or a text-direction override is rejected, not cleaned.
##   - "joined" / "left" lines for one player in one room are posted at most once per
##     ANNOUNCE_SECONDS, so joining and leaving cannot push real messages out of the history.
##   - Limits per player: message length and speed, joins and leaves together, polls,
##     management actions, room creation, rooms joined and rooms owned. Limits per room:
##     members and history. Listing rooms and deleting messages are not rate limited.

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
const JOINS_PER_MINUTE := 20
const POLLS_PER_MINUTE := 240
const MANAGES_PER_MINUTE := 20
const ANNOUNCE_SECONDS := 60

var max_message_chars := 300
var history := 200
var member_ttl_seconds := 45

var _api
var _documents
var _rooms: Dictionary = {}
## Matches what room text may not hold: C0 control characters (tab, line feed and carriage
## return included), DEL, C1 control characters (U+0080 to U+009F, which include the
## next-line character), the line and paragraph separators U+2028 and U+2029, and the
## invisible text-direction overrides U+202A to U+202E and U+2066 to U+2069 used to spoof
## names. A line break could otherwise fake a second chat line from someone else.
## Ordinary Arabic and Hebrew letters are not affected.
var _forbidden_chars := RegEx.new()


## Reads the settings, creates the official rooms and restores saved player rooms. Returns a message instead of true when core.api, document storage or the saved list is unavailable.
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
	_forbidden_chars.compile("[\\x01-\\x1F\\x7F-\\x9F\\x{2028}\\x{2029}\\x{202A}-\\x{202E}\\x{2066}-\\x{2069}]")
	_rooms.clear()
	for room in OFFICIAL:
		_rooms[room["id"]] = _new_room(room["id"], room["name"], room["topic"], "", true)
	var loaded: Dictionary = _documents.read_document("rooms", {"v": 1, "items": []})
	if not loaded.get("ok", false) or typeof(loaded["data"].get("items")) != TYPE_ARRAY:
		return "room list could not be read"
	for saved in loaded["data"]["items"]:
		_restore_saved_room(saved)
	return true


## Forgets every room. Saved player rooms stay on disk.
func module_stop(_context: Dictionary) -> void:
	_rooms.clear()


## Routes the /v1/rooms/* requests. Anything else is 404. Idle members, expired bans and
## old "joined" / "left" timestamps are cleared first.
func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var path := endpoint.get_slice("?", 0)
	var query := endpoint.get_slice("?", 1) if endpoint.contains("?") else ""
	var viewer: String = context["viewer"]
	_drop_idle_members()
	_forget_expired_bans()
	if method == "GET":
		match path:
			"/v1/rooms/list": return _list(viewer)
			"/v1/rooms/messages": return _messages(viewer, query, context)
	elif method == "POST":
		match path:
			"/v1/rooms/create": return _create(viewer, body, context)
			"/v1/rooms/join": return _join(viewer, body, context)
			"/v1/rooms/leave": return _leave(viewer, body, context)
			"/v1/rooms/say": return _say(viewer, body, context)
			"/v1/rooms/topic": return _set_topic(viewer, body, context)
			"/v1/rooms/kick": return _kick(viewer, body, context)
			"/v1/rooms/close": return _close(viewer, body, context)
			"/v1/rooms/delete_message": return _delete_message(viewer, body, context)
	return _fail(404, "Not found.")


# --- reading ----------------------------------------------------------------

## Every room with its member count, official rooms first, then by name. `joined` says whether the viewer is inside.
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


## Messages newer than `after` (at most PAGE_SIZE, the newest ones) and who is inside.
## Every successful poll also renews the viewer's membership.
func _messages(viewer: String, query: String, context: Dictionary) -> Dictionary:
	if not _allow(context, "poll:" + viewer, POLLS_PER_MINUTE, 60):
		return _fail(429, "You are refreshing too fast.")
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

## Creates a player room owned by the viewer, after checking the name, the topic, the daily limit and the room caps.
func _create(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var name := _clean_name(body.get("name"))
	if name.length() < MIN_NAME_CHARS or name.length() > MAX_NAME_CHARS:
		return _fail(400, "A room name needs %d to %d characters." % [MIN_NAME_CHARS, MAX_NAME_CHARS])
	if _is_forbidden_text(body.get("topic", "")):
		return _fail(400, "That topic contains characters that are not allowed.")
	var topic := _clean_text(body.get("topic", "")).left(MAX_TOPIC_CHARS)
	# The daily limit is counted once the name and topic are valid, so a typo costs nothing.
	# A clash with an existing name or a full room cap below still uses up one of the five.
	if not _allow(context, "create:" + viewer, CREATES_PER_DAY, 86400):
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


## Adds the viewer to a room. Announces the arrival only when the viewer was not already
## inside and has had no "joined" / "left" line in this room for ANNOUNCE_SECONDS.
func _join(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not _allow(context, "join:" + viewer, JOINS_PER_MINUTE, 60):
		return _fail(429, "You are joining rooms too fast.")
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
	_announce_presence(room, viewer, "%s joined." % viewer)
	return {"code": 200, "body": {"ok": true, "room": _summary(room)}}


## Removes the viewer from a room. Shares the join limit, and the "left" line follows the
## same once-per-ANNOUNCE_SECONDS rule as "joined".
func _leave(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not _allow(context, "join:" + viewer, JOINS_PER_MINUTE, 60):
		return _fail(429, "You are leaving rooms too fast.")
	var room := _room_of(body.get("id"))
	if room.is_empty() or not room["members"].has(viewer):
		return _fail(404, "Room not found.")
	room["members"].erase(viewer)
	_announce_presence(room, viewer, "%s left." % viewer)
	return {"code": 200, "body": {"ok": true}}


## Adds the viewer's message to a room they are inside. Also renews their membership.
func _say(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not _allow(context, "say:" + viewer, SAYS_PER_MINUTE, 60) or not _allow(context, "say-hour:" + viewer, SAYS_PER_HOUR, 3600):
		return _fail(429, "You are talking too fast.")
	var room := _room_of(body.get("id"))
	if room.is_empty() or not room["members"].has(viewer):
		return _fail(404, "Room not found.")
	if _is_forbidden_text(body.get("body")):
		return _fail(400, "That message contains characters that are not allowed.")
	var text := _clean_text(body.get("body"))
	if text.is_empty() or text.length() > max_message_chars:
		return _fail(400, "A message needs 1 to %d characters." % max_message_chars)
	room["members"][viewer] = Time.get_ticks_msec()
	var message := _add_message(room, viewer, text, false)
	return {"code": 200, "body": {"ok": true, "message": message}}


## Changes a room's topic. Owner or moderator only; the viewer must be inside the room.
func _set_topic(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var room := _room_of(body.get("id"))
	if room.is_empty() or not room["members"].has(viewer):
		return _fail(404, "Room not found.")
	if not _may_manage(room, viewer, context):
		return _fail(403, "Only the room owner or a moderator can do that.")
	if not _allow(context, "manage:" + viewer, MANAGES_PER_MINUTE, 60):
		return _fail(429, "You are changing the room too fast.")
	if _is_forbidden_text(body.get("topic", "")):
		return _fail(400, "That topic contains characters that are not allowed.")
	var topic := _clean_text(body.get("topic", "")).left(MAX_TOPIC_CHARS)
	room["topic"] = topic
	_announce(room, "%s changed the topic." % viewer)
	if not room["official"] and not _save_rooms():
		return _fail(503, "The topic changed but could not be saved. It may revert after a restart.")
	return {"code": 200, "body": {"ok": true, "room": _summary(room)}}


## Removes a member and bans them from rejoining for KICK_SECONDS. The owner cannot be removed. Owner or moderator only.
func _kick(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var room := _room_of(body.get("id"))
	if room.is_empty() or not room["members"].has(viewer):
		return _fail(404, "Room not found.")
	if not _may_manage(room, viewer, context):
		return _fail(403, "Only the room owner or a moderator can do that.")
	if not _allow(context, "manage:" + viewer, MANAGES_PER_MINUTE, 60):
		return _fail(429, "You are changing the room too fast.")
	var target: String = _api.resolve_user(body.get("user_id") if typeof(body.get("user_id")) == TYPE_STRING else "")
	if target == "" or target == viewer or target == room["owner"] or not room["members"].has(target):
		return _fail(404, "Player not found.")
	room["members"].erase(target)
	room["banned"][target] = Time.get_ticks_msec() + KICK_SECONDS * 1000
	_announce(room, "%s was removed by %s." % [target, viewer])
	return {"code": 200, "body": {"ok": true}}


## Deletes a player room and everything in it. Official rooms cannot be closed.
func _close(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var room := _room_of(body.get("id"))
	if room.is_empty() or room["official"]:
		return _fail(404, "Room not found.")
	if not _may_manage(room, viewer, context):
		return _fail(403, "Only the room owner or a moderator can do that.")
	if not _allow(context, "manage:" + viewer, MANAGES_PER_MINUTE, 60):
		return _fail(429, "You are changing the room too fast.")
	_rooms.erase(room["id"])
	if not _save_rooms():
		_rooms[room["id"]] = room
		return _fail(503, "Rooms are unavailable. Try again.")
	return {"code": 200, "body": {"ok": true}}


## Moderators blank one message in place. The slot stays, so message ids never shift.
func _delete_message(_viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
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

## A room record with no messages, members or bans. `announced` maps a player to the
## time (ticks in ms) of their last "joined" / "left" line in this room.
func _new_room(id: String, name: String, topic: String, owner: String, official: bool) -> Dictionary:
	return {
		"id": id, "name": name, "topic": topic, "owner": owner, "official": official,
		"messages": [], "next": 1, "members": {}, "banned": {}, "announced": {},
	}


## The public facts about a room, without its messages.
func _summary(room: Dictionary) -> Dictionary:
	return {
		"id": room["id"], "name": room["name"], "topic": room["topic"], "official": room["official"],
		"owner": room["owner"], "members": room["members"].size(),
	}


## The room with this id, or an empty dictionary when the id is unknown or not text.
func _room_of(id) -> Dictionary:
	if typeof(id) != TYPE_STRING or not _rooms.has(id):
		return {}
	return _rooms[id]


## Appends a message with the next id and trims the oldest ones beyond `history`.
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


## Adds a system line (join, leave, topic, removal) to a room.
func _announce(room: Dictionary, text: String) -> void:
	_add_message(room, "", text, true)


## Adds a "joined" / "left" line for `player`, unless that player already had one in this
## room during the last ANNOUNCE_SECONDS. The member list stays exact either way.
func _announce_presence(room: Dictionary, player: String, text: String) -> void:
	var now := Time.get_ticks_msec()
	if room["announced"].has(player) and now - int(room["announced"][player]) < ANNOUNCE_SECONDS * 1000:
		return
	room["announced"][player] = now
	_announce(room, text)


## True for another player's message when the viewer and the author have blocked each other. System lines are never hidden.
func _hidden_from(message: Dictionary, viewer: String) -> bool:
	return not message["system"] and message["from"] != viewer and _api.is_blocked(viewer, message["from"])


## True for the room's owner and for anyone with "content.moderate".
func _may_manage(room: Dictionary, viewer: String, context: Dictionary) -> bool:
	return room["owner"] == viewer or "content.moderate" in context["permissions"]


## True while the viewer is banned from the room; an expired ban is forgotten.
func _kicked(room: Dictionary, viewer: String) -> bool:
	if not room["banned"].has(viewer):
		return false
	if Time.get_ticks_msec() >= int(room["banned"][viewer]):
		room["banned"].erase(viewer)
		return false
	return true


## Players who have not polled for `member_ttl_seconds` are no longer inside.
func _drop_idle_members() -> void:
	var cutoff := Time.get_ticks_msec() - member_ttl_seconds * 1000
	for room in _rooms.values():
		for name in room["members"].keys():
			if int(room["members"][name]) < cutoff:
				room["members"].erase(name)


## Counts one action against a per-player limit. `rate` comes from the router.
func _allow(context: Dictionary, bucket: String, limit: int, window_seconds: int) -> bool:
	return context["rate"].call(bucket, limit, window_seconds)


## Forgets kick bans that have run out, and "joined" / "left" timestamps older than
## ANNOUNCE_SECONDS, so a room does not keep either forever.
func _forget_expired_bans() -> void:
	var now := Time.get_ticks_msec()
	for room in _rooms.values():
		for name in room["banned"].keys():
			if now >= int(room["banned"][name]):
				room["banned"].erase(name)
		for name in room["announced"].keys():
			if now - int(room["announced"][name]) >= ANNOUNCE_SECONDS * 1000:
				room["announced"].erase(name)


## Re-creates one player room from the saved list. Entries that are malformed, or whose
## id would replace an existing room (such as an official one), are skipped.
func _restore_saved_room(saved) -> void:
	if typeof(saved) != TYPE_DICTIONARY or typeof(saved.get("id")) != TYPE_STRING or typeof(saved.get("name")) != TYPE_STRING:
		return
	var id: String = saved["id"]
	if _rooms.has(id):
		return
	var topic := str(saved.get("topic", "")) if typeof(saved.get("topic", "")) == TYPE_STRING else ""
	var owner := str(saved.get("owner", "")) if typeof(saved.get("owner", "")) == TYPE_STRING else ""
	_rooms[id] = _new_room(id, saved["name"].left(MAX_NAME_CHARS), topic.left(MAX_TOPIC_CHARS), owner, false)


## A room name with single spaces, or "" when it is not text or holds forbidden characters.
func _clean_name(value) -> String:
	var text := _clean_text(value)
	while text.contains("  "):
		text = text.replace("  ", " ")
	return text


## Trimmed text, or "" when the value is not text or holds forbidden characters.
func _clean_text(value) -> String:
	if typeof(value) != TYPE_STRING:
		return ""
	var text: String = value.strip_edges()
	return "" if _forbidden_chars.search(text) != null else text


## True when the value is not text or holds forbidden characters. Empty text is allowed.
func _is_forbidden_text(value) -> bool:
	if typeof(value) != TYPE_STRING:
		return true
	return _forbidden_chars.search(value.strip_edges()) != null


## The decoded value of `key` in a "a=1&b=2" query string, or "" when it is absent.
func _query_value(query: String, key: String) -> String:
	for pair in query.split("&"):
		if pair.get_slice("=", 0) == key:
			return pair.get_slice("=", 1).uri_decode()
	return ""


## Writes the player rooms (not official ones, not messages) to the "rooms" document.
func _save_rooms() -> bool:
	var items: Array = []
	for room in _rooms.values():
		if not room["official"]:
			items.append({"id": room["id"], "name": room["name"], "topic": room["topic"], "owner": room["owner"]})
	return _documents.write_document("rooms", {"v": 1, "items": items})


## An error reply in the shape the router expects.
func _fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}
