extends RefCounted
## Notifications: a short list for each player of things that happened to them.
##
## This module only listens. Friend requests, accepted requests, new messages, comments and
## reactions arrive as events published by core services and other modules; no other module
## depends on this one, and removing it only removes the bell. Rules, all enforced here:
##   - A player reads and changes only their own list. Every request acts on the signed-in player.
##   - Nothing is created for yourself, and nothing between players where either blocked the other.
##   - Several new messages from one friend, or several reactions from one player to the same
##     post, update one entry instead of adding more. The newest MAX entries are kept.
##   - A player can mute a kind of notification; muted kinds are not created at all.
##   - Other modules may publish "notify.send" {to, kind, text, target} to notify a player.
##     Only the kinds listed in EXTERNAL_KINDS are accepted, and text is limited.
##   - Text from events is never trusted: it is built here from names, not copied from payloads.
## Each player's list is one document, so removing this module leaves core data untouched.

const ALL_KINDS := ["friend_request", "friend_accept", "message", "comment", "reaction", "system", "group", "event"]
## Kinds that other modules may create through "notify.send".
const EXTERNAL_KINDS := ["system", "group", "event"]
const MAX_TEXT_CHARS := 200
const MAX_TARGET_CHARS := 60
const LIST_POLLS_PER_MINUTE := 30
const CHANGES_PER_MINUTE := 30

var max_per_player := 100

var _api
var _documents
## Control characters and text-direction overrides are removed from text built from events.
var _forbidden_chars := RegEx.new()


## Reads the settings and subscribes to the events listed in `_subscribe`.
## Returns a message instead of true when core.api or document storage is unavailable.
func module_start(context: Dictionary) -> Variant:
	_api = context["services"].get_service("core.api")
	if _api == null:
		return "core.api is not available"
	_documents = context.get("documents")
	if _documents == null:
		return "document storage is not available"
	max_per_player = clampi(int(context["config"].get("max_per_player", 100)), 10, 500)
	_forbidden_chars.compile("[\\x00-\\x08\\x0B-\\x1F\\x7F\\x{202A}-\\x{202E}\\x{2066}-\\x{2069}]")
	_subscribe(context["events"])
	return true


## Nothing is kept in memory. The host removes the event subscriptions.
func module_stop(_context: Dictionary) -> void:
	_api = null
	_documents = null


## Routes the /v1/notifications/* requests. Anything else is 404.
func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var path := endpoint.get_slice("?", 0)
	var viewer: String = context["viewer"]
	if method == "GET" and path == "/v1/notifications/list":
		return _list(viewer, context)
	if method == "POST":
		match path:
			"/v1/notifications/read": return _mark_read(viewer, body, context)
			"/v1/notifications/clear": return _clear(viewer, body, context)
			"/v1/notifications/settings": return _set_muted(viewer, body, context)
	return _fail(404, "Not found.")


# --- requests ---------------------------------------------------------------

## The viewer's notifications, newest first, the unread count and the muted kinds.
func _list(viewer: String, context: Dictionary) -> Dictionary:
	if not context["rate"].call("notif-list:" + viewer, LIST_POLLS_PER_MINUTE, 60):
		return _fail(429, "You are refreshing too fast.")
	var data := _load(viewer)
	if data.is_empty():
		return _fail(503, "Notifications are unavailable right now.")
	var items: Array = data["items"].duplicate()
	items.reverse()
	return {"code": 200, "body": {"ok": true, "notifications": items, "unread": _unread(data), "muted": data["muted"]}}


## Marks notifications as read: the ids given in `ids`, or all of them when `all` is true.
func _mark_read(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	return _change(viewer, body, context, func(data: Dictionary, wanted) -> void:
		for item in data["items"]:
			if wanted == null or item["id"] in wanted:
				item["read"] = true)


## Deletes notifications: the ids given in `ids`, or all of them when `all` is true.
func _clear(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	return _change(viewer, body, context, func(data: Dictionary, wanted) -> void:
		data["items"] = data["items"].filter(func(item: Dictionary) -> bool: return wanted != null and item["id"] not in wanted))


## Chooses which kinds of notification the viewer does not want to receive.
## Unknown kinds are rejected. Existing entries of a muted kind stay until cleared.
func _set_muted(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not context["rate"].call("notif-change:" + viewer, CHANGES_PER_MINUTE, 60):
		return _fail(429, "You are changing settings too fast.")
	var requested = body.get("muted")
	if typeof(requested) != TYPE_ARRAY or requested.size() > ALL_KINDS.size():
		return _fail(400, "muted must be a list of kinds.")
	var muted: Array = []
	for kind in requested:
		if typeof(kind) != TYPE_STRING or kind not in ALL_KINDS:
			return _fail(400, "Unknown kind of notification.")
		if kind not in muted:
			muted.append(kind)
	var data := _load(viewer)
	if data.is_empty():
		return _fail(503, "Notifications are unavailable right now.")
	data["muted"] = muted
	if not _store(viewer, data):
		return _fail(503, "Your settings could not be saved.")
	return {"code": 200, "body": {"ok": true, "muted": muted}}


## Shared by read and clear. `ids` (a list of whole numbers, at most 100) or `all` true selects
## the entries; `apply` receives the data and the selected ids (null means all).
func _change(viewer: String, body: Dictionary, context: Dictionary, apply: Callable) -> Dictionary:
	if not context["rate"].call("notif-change:" + viewer, CHANGES_PER_MINUTE, 60):
		return _fail(429, "You are changing notifications too fast.")
	var wanted = null
	var everything: bool = typeof(body.get("all")) == TYPE_BOOL and body["all"]
	if not everything:
		var ids = body.get("ids")
		if typeof(ids) != TYPE_ARRAY or ids.is_empty() or ids.size() > 100:
			return _fail(400, "Give a list of 1 to 100 ids, or all: true.")
		wanted = []
		for id in ids:
			if typeof(id) not in [TYPE_INT, TYPE_FLOAT] or float(id) != floorf(float(id)):
				return _fail(400, "Ids must be whole numbers.")
			wanted.append(int(id))
	var data := _load(viewer)
	if data.is_empty():
		return _fail(503, "Notifications are unavailable right now.")
	apply.call(data, wanted)
	if not _store(viewer, data):
		return _fail(503, "Your change could not be saved.")
	return {"code": 200, "body": {"ok": true, "unread": _unread(data)}}


# --- events -----------------------------------------------------------------

## Subscribes to every event that becomes a notification.
func _subscribe(events) -> void:
	events.subscribe("notifications", "friends.requested", func(_topic, payload): _on_friend_request(payload))
	events.subscribe("notifications", "friends.accepted", func(_topic, payload): _on_friend_accepted(payload))
	events.subscribe("notifications", "messenger.sent", func(_topic, payload): _on_message(payload))
	events.subscribe("notifications", "activity.commented", func(_topic, payload): _on_comment(payload))
	events.subscribe("notifications", "activity.reacted", func(_topic, payload): _on_reaction(payload))
	events.subscribe("notifications", "notify.send", func(_topic, payload): _on_external(payload))


## `friends.requested` {from, to}: tells `to` that `from` wants to be friends.
func _on_friend_request(payload: Dictionary) -> void:
	var actor := _name(payload.get("from"))
	_add(_name(payload.get("to")), actor, "friend_request", "%s sent you a friend request." % actor, "friends", "")


## `friends.accepted` {user, friend}: tells `friend` (who asked) that `user` accepted.
func _on_friend_accepted(payload: Dictionary) -> void:
	var actor := _name(payload.get("user"))
	_add(_name(payload.get("friend")), actor, "friend_accept", "%s accepted your friend request." % actor, "friends", "")


## `messenger.sent` {from, to}: one entry per sender, counting the unread messages.
func _on_message(payload: Dictionary) -> void:
	var actor := _name(payload.get("from"))
	_add(_name(payload.get("to")), actor, "message", "%s sent you a message." % actor, "chat:" + actor, "")


## `activity.commented` {owner, by, post}: tells the post's owner about a comment.
func _on_comment(payload: Dictionary) -> void:
	var actor := _name(payload.get("by"))
	var post := _short(payload.get("post"), 40)
	_add(_name(payload.get("owner")), actor, "comment", "%s commented on your post." % actor, "post:" + post, "")


## `activity.reacted` {owner, by, post}: one entry per player and post.
func _on_reaction(payload: Dictionary) -> void:
	var actor := _name(payload.get("by"))
	var post := _short(payload.get("post"), 40)
	_add(_name(payload.get("owner")), actor, "reaction", "%s reacted to your post." % actor, "post:" + post, post)


## `notify.send` {to, kind, text, target}: lets another module notify a player. The kind must
## be in EXTERNAL_KINDS; the text is cleaned and shortened.
func _on_external(payload: Dictionary) -> void:
	var kind := _short(payload.get("kind"), 20)
	var text := _short(payload.get("text"), MAX_TEXT_CHARS)
	if kind not in EXTERNAL_KINDS or text.is_empty():
		return
	_add(_name(payload.get("to")), "", kind, text, _short(payload.get("target"), MAX_TARGET_CHARS), "")


## Adds one notification for `recipient`, or updates the matching unread one.
## `group` makes reactions from one actor to one post (and messages from one actor) share an entry.
func _add(recipient: String, actor: String, kind: String, text: String, target: String, group: String) -> void:
	if _api == null or recipient.is_empty() or recipient == actor:
		return
	if _api.user_id_of(recipient).is_empty():
		return
	if actor != "" and _api.is_blocked(recipient, actor):
		return
	var data := _load(recipient)
	if data.is_empty() or kind in data["muted"]:
		return
	var now := Time.get_unix_time_from_system()
	var shared: Dictionary = _find_unread(data, kind, actor, group)
	if not shared.is_empty():
		shared["at"] = now
		shared["count"] = int(shared.get("count", 1)) + 1
		if kind == "message":
			shared["text"] = "%s sent you %d messages." % [actor, shared["count"]]
	else:
		data["seq"] = int(data["seq"]) + 1
		data["items"].append({
			"id": data["seq"], "kind": kind, "actor": actor, "text": text.left(MAX_TEXT_CHARS),
			"target": target.left(MAX_TARGET_CHARS), "group": group, "at": now, "read": false, "count": 1,
		})
		while data["items"].size() > max_per_player:
			data["items"].pop_front()
	_store(recipient, data)


## The unread entry that a new event should update instead of adding another, or {}.
## Only messages and reactions are combined.
func _find_unread(data: Dictionary, kind: String, actor: String, group: String) -> Dictionary:
	if kind != "message" and kind != "reaction":
		return {}
	for item in data["items"]:
		if not item["read"] and item["kind"] == kind and item["actor"] == actor and item.get("group", "") == group:
			return item
	return {}


# --- storage ----------------------------------------------------------------

## The player's saved list, repaired so ids, counts and flags have the right type. {} when storage fails.
func _load(username: String) -> Dictionary:
	var loaded: Dictionary = _documents.read_document(_key(username), {"v": 1, "seq": 0, "items": [], "muted": []})
	if not loaded.get("ok", false):
		return {}
	var data: Dictionary = loaded["data"]
	var items: Array = []
	for item in data.get("items", []) if typeof(data.get("items")) == TYPE_ARRAY else []:
		if typeof(item) == TYPE_DICTIONARY and item.has("id") and item.has("kind"):
			# JSON returns every number as a float; ids and counts are whole numbers here.
			item["id"] = int(item["id"])
			item["count"] = int(item.get("count", 1))
			item["read"] = typeof(item.get("read")) == TYPE_BOOL and item["read"]
			items.append(item)
	var muted: Array = []
	for kind in data.get("muted", []) if typeof(data.get("muted")) == TYPE_ARRAY else []:
		if typeof(kind) == TYPE_STRING and kind in ALL_KINDS:
			muted.append(kind)
	return {"v": 1, "seq": int(data.get("seq", 0)), "items": items, "muted": muted}


## Saves the player's list. False when storage refused the write.
func _store(username: String, data: Dictionary) -> bool:
	return bool(_documents.write_document(_key(username), data))


## The document name for a player: "n" and the digits of their User ID.
func _key(username: String) -> String:
	return "n" + _api.user_id_of(username).replace("-", "")


## How many entries are unread.
func _unread(data: Dictionary) -> int:
	var total := 0
	for item in data["items"]:
		if not item["read"]:
			total += 1
	return total


# --- text -------------------------------------------------------------------

## An account name from an event payload, or "" when it is not text.
func _name(value) -> String:
	return _short(value, 40)


## Trimmed text of at most `limit` characters without forbidden characters, or "".
func _short(value, limit: int) -> String:
	if typeof(value) != TYPE_STRING:
		return ""
	var text: String = value.strip_edges()
	if _forbidden_chars.search(text) != null:
		return ""
	return text.left(limit)


## An error reply in the shape the router expects.
func _fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}
