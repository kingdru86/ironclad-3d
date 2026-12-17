extends RefCounted
## Private messages between friends.
##
## Rules, all enforced here and never by the client:
##   - Only friends can start or continue a conversation, and never across a block.
##   - A blocked player cannot read or send; the answers match "no such player".
##   - You can delete only your own messages (the text is removed, the slot stays).
##   - Reports keep a copy of the message so staff can act even after deletion.
## Each conversation is one document, so removing this module leaves core data untouched.

const PAGE_SIZE := 50
const MAX_REPORTS := 1000
const MAX_REASON_CHARS := 200
const REPORTS_PER_HOUR := 10
const SENDS_PER_HOUR := 300

var max_message_chars := 1000
var max_history := 500
var sends_per_minute := 20

var _api
var _events
var _documents
var _index: Dictionary = {}
var _loaded: Dictionary = {}
var _control_chars := RegEx.new()


func module_start(context: Dictionary) -> Variant:
	_api = context["services"].get_service("core.api")
	if _api == null:
		return "core.api is not available"
	_documents = context.get("documents")
	if _documents == null:
		return "document storage is not available"
	_events = context["events"]
	max_message_chars = clampi(int(context["config"].get("max_message_chars", 1000)), 1, 4000)
	max_history = clampi(int(context["config"].get("max_history", 500)), 10, 5000)
	sends_per_minute = clampi(int(context["config"].get("sends_per_minute", 20)), 1, 120)
	_control_chars.compile("[\\x01-\\x08\\x0B-\\x1F\\x7F]")
	var loaded: Dictionary = _documents.read_document("index", {"v": 1, "peers": {}})
	if not loaded.get("ok", false) or typeof(loaded["data"].get("peers")) != TYPE_DICTIONARY:
		return "message index could not be read"
	_index = loaded["data"]
	_loaded.clear()
	return true


func module_stop(_context: Dictionary) -> void:
	_loaded.clear()
	_index = {}


func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var path := endpoint.get_slice("?", 0)
	var query := endpoint.get_slice("?", 1) if endpoint.contains("?") else ""
	var viewer: String = context["viewer"]
	if method == "GET":
		match path:
			"/v1/messages/conversations": return _conversations(viewer)
			"/v1/messages/thread": return _thread(viewer, query)
			"/v1/messages/reports": return _reports(context)
	elif method == "POST":
		match path:
			"/v1/messages/send": return _send(viewer, body, context)
			"/v1/messages/delete": return _delete(viewer, body)
			"/v1/messages/report": return _report(viewer, body, context)
	return _fail(404, "Not found.")


# --- reading ----------------------------------------------------------------

func _conversations(viewer: String) -> Dictionary:
	var me: String = _api.user_id_of(viewer)
	var rows: Array = []
	var unread_total := 0
	for peer_id in _index["peers"].get(me, []):
		var peer: String = _api.resolve_user(str(peer_id))
		if peer == "" or _api.is_blocked(viewer, peer):
			continue
		var conversation := _load(me, str(peer_id))
		var unread := _unread(conversation, me)
		var last: Dictionary = {}
		if not conversation["messages"].is_empty():
			last = _public(conversation["messages"].back(), me)
		rows.append({"peer": _api.card_of(peer), "last": last, "unread": unread})
		unread_total += unread
	rows.sort_custom(func(a, b): return float(a["last"].get("at", 0)) > float(b["last"].get("at", 0)))
	return {"code": 200, "body": {"ok": true, "conversations": rows, "unread": unread_total}}


func _thread(viewer: String, query: String) -> Dictionary:
	var peer := _peer_from(viewer, _query_value(query, "user_id"))
	if peer == "":
		return _fail(404, "Player not found.")
	var me: String = _api.user_id_of(viewer)
	var peer_id: String = _api.user_id_of(peer)
	var conversation := _load(me, peer_id)
	var after := int(_query_value(query, "after"))
	var visible: Array = []
	for message in conversation["messages"]:
		if int(message["id"]) > after:
			visible.append(_public(message, me))
	if visible.size() > PAGE_SIZE:
		visible = visible.slice(visible.size() - PAGE_SIZE)
	if not conversation["messages"].is_empty():
		var newest := int(conversation["messages"].back()["id"])
		if int(conversation["read"].get(me, 0)) < newest:
			conversation["read"][me] = newest
			_store(conversation)
	return {"code": 200, "body": {"ok": true, "peer": _api.card_of(peer), "messages": visible}}


# --- writing ----------------------------------------------------------------

func _send(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not context["rate"].call("send:" + viewer, sends_per_minute, 60) or not context["rate"].call("send-hour:" + viewer, SENDS_PER_HOUR, 3600):
		return _fail(429, "You are sending messages too fast.")
	var peer := _peer_from(viewer, body.get("user_id"))
	if peer == "" or not _api.are_friends(viewer, peer):
		return _fail(404, "Player not found.")
	var text := _clean_text(body.get("body"))
	if text.is_empty() or text.length() > max_message_chars:
		return _fail(400, "A message needs 1 to %d characters." % max_message_chars)
	var me: String = _api.user_id_of(viewer)
	var peer_id: String = _api.user_id_of(peer)
	var conversation := _load(me, peer_id)
	var message := {"id": int(conversation["next"]), "from": me, "body": text, "at": Time.get_unix_time_from_system(), "deleted": false}
	conversation["next"] = int(conversation["next"]) + 1
	conversation["messages"].append(message)
	while conversation["messages"].size() > max_history:
		conversation["messages"].pop_front()
	if not _store(conversation) or not _remember_pair(me, peer_id):
		_loaded.erase(_key(me, peer_id))
		return _fail(503, "Messages are unavailable. Try again.")
	_events.publish("messenger.sent", {"from": viewer, "to": peer})
	return {"code": 200, "body": {"ok": true, "message": _public(message, me)}}


func _delete(viewer: String, body: Dictionary) -> Dictionary:
	var peer := _peer_from(viewer, body.get("user_id"))
	if peer == "":
		return _fail(404, "Player not found.")
	var me: String = _api.user_id_of(viewer)
	var conversation := _load(me, _api.user_id_of(peer))
	var message := _find(conversation, body.get("id"))
	if message.is_empty() or message["from"] != me:
		return _fail(404, "Message not found.")
	message["deleted"] = true
	message["body"] = ""
	if not _store(conversation):
		_loaded.erase(_key(me, _api.user_id_of(peer)))
		return _fail(503, "Messages are unavailable. Try again.")
	return {"code": 200, "body": {"ok": true}}


func _report(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not context["rate"].call("report:" + viewer, REPORTS_PER_HOUR, 3600):
		return _fail(429, "Too many reports. Try again later.")
	var peer := _peer_from(viewer, body.get("user_id"))
	if peer == "":
		return _fail(404, "Player not found.")
	var me: String = _api.user_id_of(viewer)
	var conversation := _load(me, _api.user_id_of(peer))
	var message := _find(conversation, body.get("id"))
	# Only messages from the other player can be reported, and only while they exist.
	if message.is_empty() or message["from"] == me or message["deleted"]:
		return _fail(404, "Message not found.")
	var reason := _clean_text(body.get("reason", "")).left(MAX_REASON_CHARS)
	var loaded: Dictionary = _documents.read_document("reports", {"v": 1, "items": []})
	if not loaded.get("ok", false):
		return _fail(503, "Reports are unavailable. Try again.")
	var items: Array = loaded["data"]["items"]
	items.append({"reporter": viewer, "accused": peer, "message_id": message["id"], "body": message["body"], "reason": reason, "at": Time.get_unix_time_from_system()})
	while items.size() > MAX_REPORTS:
		items.pop_front()
	if not _documents.write_document("reports", loaded["data"]):
		return _fail(503, "Reports are unavailable. Try again.")
	return {"code": 200, "body": {"ok": true}}


func _reports(context: Dictionary) -> Dictionary:
	if "content.moderate" not in context["permissions"]:
		return _fail(403, "You do not have permission to do that.")
	var loaded: Dictionary = _documents.read_document("reports", {"v": 1, "items": []})
	if not loaded.get("ok", false):
		return _fail(503, "Reports are unavailable. Try again.")
	return {"code": 200, "body": {"ok": true, "reports": loaded["data"]["items"]}}


# --- helpers ----------------------------------------------------------------

## The other player's account name when `viewer` may talk about them, else "".
## Unknown players, yourself and blocks in either direction all look the same.
func _peer_from(viewer: String, lookup) -> String:
	if typeof(lookup) != TYPE_STRING:
		return ""
	var peer: String = _api.resolve_user(lookup)
	if peer == "" or peer == viewer or _api.is_blocked(viewer, peer):
		return ""
	return peer


## Trimmed text without control characters, or "" when the value is not a string.
func _clean_text(value) -> String:
	if typeof(value) != TYPE_STRING:
		return ""
	var text: String = value.strip_edges()
	if _control_chars.search(text) != null:
		return ""
	return text


func _query_value(query: String, key: String) -> String:
	for pair in query.split("&"):
		if pair.get_slice("=", 0) == key:
			return pair.get_slice("=", 1).uri_decode()
	return ""


func _find(conversation: Dictionary, id) -> Dictionary:
	if typeof(id) != TYPE_INT and typeof(id) != TYPE_FLOAT:
		return {}
	for message in conversation["messages"]:
		if int(message["id"]) == int(id):
			return message
	return {}


func _unread(conversation: Dictionary, me: String) -> int:
	var seen := int(conversation["read"].get(me, 0))
	var count := 0
	for message in conversation["messages"]:
		if int(message["id"]) > seen and message["from"] != me and not message["deleted"]:
			count += 1
	return count


## A message as a player sees it: who sent it (mine or theirs) and its text.
func _public(message: Dictionary, me: String) -> Dictionary:
	return {
		"id": message["id"],
		"mine": message["from"] == me,
		"body": message["body"],
		"deleted": message["deleted"],
		"at": message["at"],
	}


func _key(first: String, second: String) -> String:
	var ids := [first, second]
	ids.sort()
	# User IDs look like "395-1246"; document keys may only hold letters, digits and "_".
	return "c%s_%s" % [str(ids[0]).replace("-", ""), str(ids[1]).replace("-", "")]


func _load(first: String, second: String) -> Dictionary:
	var key := _key(first, second)
	if not _loaded.has(key):
		var loaded: Dictionary = _documents.read_document(key, {"v": 1, "key": key, "next": 1, "messages": [], "read": {}})
		_loaded[key] = loaded["data"] if loaded.get("ok", false) else {"v": 1, "key": key, "next": 1, "messages": [], "read": {}}
		if _loaded.size() > 200:
			_loaded.erase(_loaded.keys()[0])
	return _loaded[key]


func _store(conversation: Dictionary) -> bool:
	return _documents.write_document(str(conversation["key"]), conversation)


## Both players list each other, so either can find the conversation.
func _remember_pair(first: String, second: String) -> bool:
	var changed := false
	for pair in [[first, second], [second, first]]:
		var peers: Array = _index["peers"].get(pair[0], [])
		if pair[1] not in peers:
			peers.append(pair[1])
			_index["peers"][pair[0]] = peers
			changed = true
	return not changed or _documents.write_document("index", _index)


func _fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}
