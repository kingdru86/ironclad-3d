extends RefCounted
## Chat rooms part "moderation": looking after a room. Routes (paths unchanged from before the split):
##   POST /v1/rooms/topic            change the topic (the viewer must be inside)
##   POST /v1/rooms/kick             remove a member, who cannot rejoin for KICK_SECONDS;
##                                   the owner cannot be removed (the viewer must be inside)
##   POST /v1/rooms/close            delete a player room; official rooms cannot be closed
##   POST /v1/rooms/delete_message   blank one message in place, so ids never shift
## The room owner, or anyone with "content.moderate", may change the topic, remove a member
## and close a player room. Only "content.moderate" can delete a message.
## Removal bans live in memory and are lost when the server restarts.
## Without this part those routes answer 404 and nobody is kept out of a room.

const ID := "chatrooms-moderation"
const MAX_TOPIC_CHARS := 120
const KICK_SECONDS := 600
const MANAGES_PER_MINUTE := 20

## Removal bans: room id -> {player: time in msec when the ban ends}.
var banned := {}
var _rooms


## Joins the chat rooms. Does nothing when the chatrooms module is off.
func module_start(context: Dictionary) -> Variant:
	_rooms = context["services"].get_service("chatrooms.rooms")
	if _rooms != null:
		_rooms.register_part(ID, self)
	return true


## Leaves the chat rooms. Every ban is forgotten.
func module_stop(_context: Dictionary) -> void:
	if _rooms != null:
		_rooms.unregister_part(ID)
	_rooms = null
	banned.clear()


## The routes this part serves.
func chatrooms_routes() -> Dictionary:
	return {
		"POST /v1/rooms/topic": set_topic,
		"POST /v1/rooms/kick": kick,
		"POST /v1/rooms/close": close,
		"POST /v1/rooms/delete_message": delete_message,
	}


## A removed player is refused while their ban lasts; an expired ban is forgotten.
func chatrooms_refuse_join(room: Dictionary, viewer: String) -> String:
	var bans: Dictionary = banned.get(room["id"], {})
	if not bans.has(viewer):
		return ""
	if Time.get_ticks_msec() >= int(bans[viewer]):
		bans.erase(viewer)
		return ""
	return "You were removed from this room. Try again later."


## Forgets bans that have run out, so a room does not keep them forever.
func chatrooms_tidy() -> void:
	var now := Time.get_ticks_msec()
	for id in banned.keys():
		for name in banned[id].keys():
			if now >= int(banned[id][name]):
				banned[id].erase(name)
		if banned[id].is_empty():
			banned.erase(id)


## A closed room's bans go with it.
func chatrooms_room_closed(id: String) -> void:
	banned.erase(id)


## Changes a room's topic. Owner or moderator only; the viewer must be inside the room.
func set_topic(viewer: String, body: Dictionary, context: Dictionary, rooms) -> Dictionary:
	var room: Dictionary = rooms.room_of(body.get("id"))
	if room.is_empty() or not room["members"].has(viewer):
		return rooms.fail(404, "Room not found.")
	if not rooms.may_manage(room, viewer, context):
		return rooms.fail(403, "Only the room owner or a moderator can do that.")
	if not rooms.allow(context, "manage:" + viewer, MANAGES_PER_MINUTE, 60):
		return rooms.fail(429, "You are changing the room too fast.")
	if rooms.is_forbidden_text(body.get("topic", "")):
		return rooms.fail(400, "That topic contains characters that are not allowed.")
	room["topic"] = rooms.clean_text(body.get("topic", "")).left(MAX_TOPIC_CHARS)
	rooms.announce(room, "%s changed the topic." % viewer)
	if not room["official"] and not rooms.save_rooms():
		return rooms.fail(503, "The topic changed but could not be saved. It may revert after a restart.")
	return {"code": 200, "body": {"ok": true, "room": rooms.summary(room)}}


## Removes a member and bans them from rejoining for KICK_SECONDS. The owner cannot be removed. Owner or moderator only.
func kick(viewer: String, body: Dictionary, context: Dictionary, rooms) -> Dictionary:
	var room: Dictionary = rooms.room_of(body.get("id"))
	if room.is_empty() or not room["members"].has(viewer):
		return rooms.fail(404, "Room not found.")
	if not rooms.may_manage(room, viewer, context):
		return rooms.fail(403, "Only the room owner or a moderator can do that.")
	if not rooms.allow(context, "manage:" + viewer, MANAGES_PER_MINUTE, 60):
		return rooms.fail(429, "You are changing the room too fast.")
	var target: String = rooms.api.resolve_user(body.get("user_id") if typeof(body.get("user_id")) == TYPE_STRING else "")
	if target == "" or target == viewer or target == room["owner"] or not room["members"].has(target):
		return rooms.fail(404, "Player not found.")
	rooms.remove_member(room, target)
	if not banned.has(room["id"]):
		banned[room["id"]] = {}
	banned[room["id"]][target] = Time.get_ticks_msec() + KICK_SECONDS * 1000
	rooms.announce(room, "%s was removed by %s." % [target, viewer])
	return {"code": 200, "body": {"ok": true}}


## Deletes a player room and everything in it. Official rooms cannot be closed.
func close(viewer: String, body: Dictionary, context: Dictionary, rooms) -> Dictionary:
	var room: Dictionary = rooms.room_of(body.get("id"))
	if room.is_empty() or room["official"]:
		return rooms.fail(404, "Room not found.")
	if not rooms.may_manage(room, viewer, context):
		return rooms.fail(403, "Only the room owner or a moderator can do that.")
	if not rooms.allow(context, "manage:" + viewer, MANAGES_PER_MINUTE, 60):
		return rooms.fail(429, "You are changing the room too fast.")
	if not rooms.close_room(room):
		return rooms.fail(503, "Rooms are unavailable. Try again.")
	return {"code": 200, "body": {"ok": true}}


## Moderators blank one message in place. The slot stays, so message ids never shift.
func delete_message(_viewer: String, body: Dictionary, context: Dictionary, rooms) -> Dictionary:
	if "content.moderate" not in context["permissions"]:
		return rooms.fail(403, "You do not have permission to do that.")
	var room: Dictionary = rooms.room_of(body.get("id"))
	if room.is_empty():
		return rooms.fail(404, "Room not found.")
	var wanted = body.get("message_id")
	if typeof(wanted) != TYPE_INT and typeof(wanted) != TYPE_FLOAT:
		return rooms.fail(404, "Message not found.")
	for message in room["messages"]:
		if int(message["id"]) == int(wanted) and not message["system"]:
			message["body"] = ""
			message["deleted"] = true
			return {"code": 200, "body": {"ok": true}}
	return rooms.fail(404, "Message not found.")
