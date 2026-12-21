extends RefCounted
## Private messages between two players.
##
## Rules, all enforced here and never by the client:
##   - Sending needs a current friendship. If two players stop being friends, they can
##     still read the history they already have, but neither can send.
##   - A block in either direction hides the conversation and rejects every action; the
##     answers match "no such player".
##   - You can delete only your own messages (the text is removed, the slot stays).
##   - You can report only the other player's messages that still exist. A report keeps a
##     copy of the text, so staff can act even if the sender deletes it afterwards.
##   - Messages and report reasons are one line. Text holding a control character (line
##     breaks and tabs included) or a text-direction override is rejected, not cleaned.
##   - A conversation that cannot be read from storage answers 503 and is never
##     overwritten, so a damaged file is not replaced by an empty one.
##   - Limits per player: message length and send speed, reports, deletes, and how fast
##     threads and the conversation list can be requested.
## Each conversation is one document, so removing this module leaves core data untouched.

const PAGE_SIZE := 50
const MAX_REPORTS := 1000
const MAX_REASON_CHARS := 200
const REPORTS_PER_HOUR := 10
const SENDS_PER_HOUR := 300
const THREAD_POLLS_PER_MINUTE := 120
const LIST_POLLS_PER_MINUTE := 30
const DELETES_PER_MINUTE := 30
const MAX_CACHED := 200
## The conversation list shows this many of the viewer's most recently active conversations.
## Reading each one costs a storage read when it is not cached, so the list is bounded.
const MAX_LIST_ROWS := 100

var max_message_chars := 1000
var max_history := 500
var sends_per_minute := 20

var _api
var _events
var _documents
var _index: Dictionary = {}
var _loaded: Dictionary = {}
## Matches what a message may not hold: C0 control characters (tab, line feed and carriage
## return included), DEL, C1 control characters (U+0080 to U+009F), the line and paragraph
## separators U+2028 and U+2029, and the invisible text-direction overrides U+202A to U+202E
## and U+2066 to U+2069. A line break could otherwise fake a "You:" line in the chat window.
var _forbidden_chars := RegEx.new()


## Reads the settings and the conversation index. Returns a message instead of true when core.api, document storage or the index is unavailable.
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
	_forbidden_chars.compile("[\\x01-\\x1F\\x7F-\\x9F\\x{2028}\\x{2029}\\x{202A}-\\x{202E}\\x{2066}-\\x{2069}]")
	var loaded: Dictionary = _documents.read_document("index", {"v": 1, "peers": {}})
	if not loaded.get("ok", false) or typeof(loaded["data"].get("peers")) != TYPE_DICTIONARY:
		return "message index could not be read"
	_index = loaded["data"]
	_loaded.clear()
	return true


## Forgets the in-memory copies. Saved conversations are left untouched.
func module_stop(_context: Dictionary) -> void:
	_loaded.clear()
	_index = {}


## Routes the /v1/messages/* requests. Anything else is 404.
func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var path := endpoint.get_slice("?", 0)
	var query := endpoint.get_slice("?", 1) if endpoint.contains("?") else ""
	var viewer: String = context["viewer"]
	if method == "GET":
		match path:
			"/v1/messages/conversations": return _conversations(viewer, context)
			"/v1/messages/thread": return _thread(viewer, query, context)
			"/v1/messages/reports": return _reports(context)
	elif method == "POST":
		match path:
			"/v1/messages/send": return _send(viewer, body, context)
			"/v1/messages/delete": return _delete(viewer, body, context)
			"/v1/messages/report": return _report(viewer, body, context)
			"/v1/messages/reports/resolve": return _resolve_report(body, context)
	return _fail(404, "Not found.")


# --- reading ----------------------------------------------------------------

## The viewer's MAX_LIST_ROWS most recently active conversations, newest first, with the last
## message and unread count. Conversations with players the viewer has blocked (or who blocked
## them) are left out, and so are conversations that cannot be read from storage right now.
## "unread" counts only the conversations listed.
func _conversations(viewer: String, context: Dictionary) -> Dictionary:
	if not context["rate"].call("list:" + viewer, LIST_POLLS_PER_MINUTE, 60):
		return _fail(429, "You are refreshing too fast.")
	var me: String = _api.user_id_of(viewer)
	var rows: Array = []
	var unread_total := 0
	var peer_ids: Array = _index["peers"].get(me, [])
	# The index keeps peers in order of last activity (see _remember_pair), newest last.
	for peer_id in peer_ids.slice(maxi(0, peer_ids.size() - MAX_LIST_ROWS)):
		var peer: String = _api.resolve_user(str(peer_id))
		if peer == "" or _api.is_blocked(viewer, peer):
			continue
		var conversation := _load(me, str(peer_id))
		if conversation.is_empty():
			continue
		var unread := _unread(conversation, me)
		var last: Dictionary = {}
		if not conversation["messages"].is_empty():
			last = _public(conversation["messages"].back(), me)
		rows.append({"peer": _api.card_of(peer), "last": last, "unread": unread})
		unread_total += unread
	rows.sort_custom(func(a, b): return float(a["last"].get("at", 0)) > float(b["last"].get("at", 0)))
	return {"code": 200, "body": {"ok": true, "conversations": rows, "unread": unread_total}}


## Messages newer than `after` (at most PAGE_SIZE, the newest ones). Reading a thread
## marks everything in it as read for the viewer.
func _thread(viewer: String, query: String, context: Dictionary) -> Dictionary:
	if not context["rate"].call("thread:" + viewer, THREAD_POLLS_PER_MINUTE, 60):
		return _fail(429, "You are refreshing too fast.")
	var peer := _peer_from(viewer, _query_value(query, "user_id"))
	if peer == "":
		return _fail(404, "Player not found.")
	var me: String = _api.user_id_of(viewer)
	var peer_id: String = _api.user_id_of(peer)
	var conversation := _load(me, peer_id)
	if conversation.is_empty():
		return _fail(503, "Messages are unavailable. Try again.")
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

## Appends a message from the viewer to a friend, then tells other modules via "messenger.sent".
func _send(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not context["rate"].call("send:" + viewer, sends_per_minute, 60) or not context["rate"].call("send-hour:" + viewer, SENDS_PER_HOUR, 3600):
		return _fail(429, "You are sending messages too fast.")
	var peer := _peer_from(viewer, body.get("user_id"))
	if peer == "" or not _api.are_friends(viewer, peer):
		return _fail(404, "Player not found.")
	if _is_forbidden_text(body.get("body")):
		return _fail(400, "That message contains characters that are not allowed.")
	var text := _clean_text(body.get("body"))
	if text.is_empty() or text.length() > max_message_chars:
		return _fail(400, "A message needs 1 to %d characters." % max_message_chars)
	var me: String = _api.user_id_of(viewer)
	var peer_id: String = _api.user_id_of(peer)
	var conversation := _load(me, peer_id)
	if conversation.is_empty():
		return _fail(503, "Messages are unavailable. Try again.")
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


## Blanks one of the viewer's own messages. The slot stays so ids never shift. A message
## that is already deleted counts as not found, so repeating a delete writes nothing.
func _delete(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not context["rate"].call("delete:" + viewer, DELETES_PER_MINUTE, 60):
		return _fail(429, "You are deleting too fast.")
	var peer := _peer_from(viewer, body.get("user_id"))
	if peer == "":
		return _fail(404, "Player not found.")
	var me: String = _api.user_id_of(viewer)
	var conversation := _load(me, _api.user_id_of(peer))
	if conversation.is_empty():
		return _fail(503, "Messages are unavailable. Try again.")
	var message := _find(conversation, body.get("id"))
	if message.is_empty() or message["from"] != me or message["deleted"]:
		return _fail(404, "Message not found.")
	message["deleted"] = true
	message["body"] = ""
	if not _store(conversation):
		_loaded.erase(_key(me, _api.user_id_of(peer)))
		return _fail(503, "Messages are unavailable. Try again.")
	return {"code": 200, "body": {"ok": true}}


## Saves a copy of one of the other player's messages for moderators. The optional reason
## follows the same character rules as a message and is cut to MAX_REASON_CHARS.
## A player who has blocked the other (or was blocked) cannot report: see `_peer_from`.
func _report(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not context["rate"].call("report:" + viewer, REPORTS_PER_HOUR, 3600):
		return _fail(429, "Too many reports. Try again later.")
	var peer := _peer_from(viewer, body.get("user_id"))
	if peer == "":
		return _fail(404, "Player not found.")
	if _is_forbidden_text(body.get("reason", "")):
		return _fail(400, "That reason contains characters that are not allowed.")
	var me: String = _api.user_id_of(viewer)
	var conversation := _load(me, _api.user_id_of(peer))
	if conversation.is_empty():
		return _fail(503, "Messages are unavailable. Try again.")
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


## The saved reports. Only players with "content.moderate" may read them.
func _reports(context: Dictionary) -> Dictionary:
	if "content.moderate" not in context["permissions"]:
		return _fail(403, "You do not have permission to do that.")
	var loaded: Dictionary = _documents.read_document("reports", {"v": 1, "items": []})
	if not loaded.get("ok", false):
		return _fail(503, "Reports are unavailable. Try again.")
	var rows: Array = []
	for item in loaded["data"]["items"]:
		var row: Dictionary = item.duplicate()
		row["id"] = _report_id(item)
		rows.append(row)
	return {"code": 200, "body": {"ok": true, "reports": rows}}


## Closes one report (removes it from the saved list). Only players with "content.moderate"
## may do this. The reported message itself is not changed: only its sender or the
## recipient can delete a message, and moderators act on the account through the staff tools.
func _resolve_report(body: Dictionary, context: Dictionary) -> Dictionary:
	if "content.moderate" not in context["permissions"]:
		return _fail(403, "You do not have permission to do that.")
	if typeof(body.get("report_id")) != TYPE_STRING:
		return _fail(400, "Provide a report id.")
	var loaded: Dictionary = _documents.read_document("reports", {"v": 1, "items": []})
	if not loaded.get("ok", false):
		return _fail(503, "Reports are unavailable. Try again.")
	var items: Array = loaded["data"]["items"]
	for index in items.size():
		if _report_id(items[index]) == body["report_id"]:
			items.remove_at(index)
			if not _documents.write_document("reports", loaded["data"]):
				return _fail(503, "Reports are unavailable. Try again.")
			return {"code": 200, "body": {"ok": true}}
	return _fail(404, "Report not found.")


## A report's identity: when it was made (milliseconds), who made it and which message.
func _report_id(item: Dictionary) -> String:
	return "%d-%s-%d" % [int(float(item.get("at", 0)) * 1000.0), str(item.get("reporter", "")), int(item.get("message_id", 0))]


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


## Trimmed text, or "" when the value is not text or holds forbidden characters.
func _clean_text(value) -> String:
	if typeof(value) != TYPE_STRING:
		return ""
	var text: String = value.strip_edges()
	if _forbidden_chars.search(text) != null:
		return ""
	return text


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


## The message with this numeric id, or an empty dictionary when the id is not a number or unknown.
func _find(conversation: Dictionary, id) -> Dictionary:
	if typeof(id) != TYPE_INT and typeof(id) != TYPE_FLOAT:
		return {}
	for message in conversation["messages"]:
		if int(message["id"]) == int(id):
			return message
	return {}


## Messages from the other player that arrived after the viewer's read pointer and still exist.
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


## The document name for a pair of players. It is the same whichever order the two ids are given in.
func _key(first: String, second: String) -> String:
	var ids := [first, second]
	ids.sort()
	# User IDs look like "395-1246"; document keys may only hold letters, digits and "_".
	return "c%s_%s" % [str(ids[0]).replace("-", ""), str(ids[1]).replace("-", "")]


## The conversation document, read once and then kept in memory. The MAX_CACHED most
## recently used conversations stay cached (each use moves one to the back of the
## dictionary; the one at the front is dropped first). A conversation that does not exist
## yet starts empty. When storage cannot read it, or it is not shaped like a conversation,
## this returns {} and caches nothing, so callers answer 503 instead of overwriting it.
func _load(first: String, second: String) -> Dictionary:
	var key := _key(first, second)
	if _loaded.has(key):
		var cached: Dictionary = _loaded[key]
		_loaded.erase(key)
		_loaded[key] = cached
		return cached
	var loaded: Dictionary = _documents.read_document(key, {"v": 1, "key": key, "next": 1, "messages": [], "read": {}})
	if not loaded.get("ok", false):
		return {}
	var data = loaded["data"]
	if typeof(data.get("messages")) != TYPE_ARRAY or typeof(data.get("read")) != TYPE_DICTIONARY:
		return {}
	data["key"] = key
	_loaded[key] = data
	if _loaded.size() > MAX_CACHED:
		_loaded.erase(_loaded.keys()[0])
	return data


## Saves one conversation document. False when storage refused the write.
func _store(conversation: Dictionary) -> bool:
	return _documents.write_document(str(conversation["key"]), conversation)


## Records that the two players share a conversation (each lists the other) and moves each to
## the end of the other's list, so the lists run from least to most recently active. The index
## is saved only when an entry was added or moved.
func _remember_pair(first: String, second: String) -> bool:
	var changed := false
	for pair in [[first, second], [second, first]]:
		var peers: Array = _index["peers"].get(pair[0], [])
		if peers.is_empty() or peers.back() != pair[1]:
			peers.erase(pair[1])
			peers.append(pair[1])
			_index["peers"][pair[0]] = peers
			changed = true
	return not changed or _documents.write_document("index", _index)


## An error reply in the shape the router expects.
func _fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}
