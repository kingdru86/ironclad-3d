extends RefCounted
## Community events: a player schedules something for a future time and others answer
## "going", "maybe" or "no".
##
## Rules, all enforced here and never by the client:
##   - An event starts between one minute and one year from now. Past events are listed until
##     ENDED_GRACE_SECONDS after their start, then deleted the next time anyone asks.
##   - "public" events are seen by everyone; "friends" events only by the creator and the
##     creator's friends. Nobody sees (or answers) an event whose creator they have blocked
##     or who blocked them. Hidden events answer exactly like missing ones.
##   - Only the creator, or a moderator ("content.moderate"), cancels an event.
##   - A creator has at most `max_active_per_player` upcoming events, and the whole server at
##     most MAX_EVENTS. Each event holds at most MAX_ATTENDEES answers.
##   - When someone answers "going", the creator is told through "notify.send".
##   - Text with control characters or text-direction overrides is rejected, not cleaned.
## All events are one document, so removing this module leaves core data untouched.

const VISIBILITIES := ["public", "friends"]
const ANSWERS := ["going", "maybe", "no"]
const MIN_LEAD_SECONDS := 60
const MAX_LEAD_SECONDS := 365 * 86400
const ENDED_GRACE_SECONDS := 6 * 3600
const MAX_TITLE_CHARS := 60
const MAX_DESCRIPTION_CHARS := 300
const MAX_EVENTS := 1000
const MAX_ATTENDEES := 500
const LIST_LIMIT := 100
const LISTS_PER_MINUTE := 30
const CHANGES_PER_MINUTE := 30
const CREATES_PER_DAY := 20

var max_active_per_player := 5

var _api
var _documents
var _events
var _state: Dictionary = {"v": 1, "seq": 0, "items": []}
## Control characters and text-direction overrides.
var _forbidden_chars := RegEx.new()


## Reads the settings and the saved events. Returns a message instead of true when core.api,
## document storage or the saved events are unavailable.
func module_start(context: Dictionary) -> Variant:
	_api = context["services"].get_service("core.api")
	if _api == null:
		return "core.api is not available"
	_documents = context.get("documents")
	if _documents == null:
		return "document storage is not available"
	_events = context["events"]
	max_active_per_player = clampi(int(context["config"].get("max_active_per_player", 5)), 1, 50)
	_forbidden_chars.compile("[\\x00-\\x08\\x0B-\\x1F\\x7F\\x{202A}-\\x{202E}\\x{2066}-\\x{2069}]")
	if not _reload():
		return "the events could not be read"
	_events.subscribe(str(context.get("id", "events")), "search.query", _on_search)
	return true


## Community search: events the viewer may see whose title holds the query.
func _on_search(_topic: String, asked: Dictionary) -> void:
	var query := str(asked.get("query", ""))
	var viewer := str(asked.get("viewer", ""))
	_forget_ended()
	for event: Dictionary in _state["items"]:
		if query in str(event["title"]).to_lower() and _may_see(viewer, event, asked) and asked.get("add") is Callable:
			asked["add"].call({"kind": "event", "id": event["id"], "title": event["title"],
				"subtitle": Time.get_datetime_string_from_unix_time(int(event.get("starts_at", 0)), true).left(16) + " UTC"})


## Forgets the in-memory copy. Saved events are left untouched.
func module_stop(context: Dictionary) -> void:
	if _events != null:
		_events.unsubscribe_owner(str(context.get("id", "events")))
	_state = {"v": 1, "seq": 0, "items": []}


## Routes the /v1/events/* requests. Anything else is 404.
func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var path := endpoint.get_slice("?", 0)
	var viewer: String = context["viewer"]
	if method == "GET" and path == "/v1/events/list":
		return _list(viewer, context)
	if method == "POST":
		if not context["rate"].call("events-change:" + viewer, CHANGES_PER_MINUTE, 60):
			return _fail(429, "You are changing events too fast.")
		match path:
			"/v1/events/create": return _create(viewer, body, context)
			"/v1/events/answer": return _answer(viewer, body, context)
			"/v1/events/cancel": return _cancel(viewer, body, context)
	return _fail(404, "Not found.")


## Upcoming events the viewer may see, soonest first (at most LIST_LIMIT), each with the
## viewer's own answer and how many are going. Ended events are deleted first.
func _list(viewer: String, context: Dictionary) -> Dictionary:
	if not context["rate"].call("events-list:" + viewer, LISTS_PER_MINUTE, 60):
		return _fail(429, "You are refreshing too fast.")
	_forget_ended()
	var rows: Array = []
	for event in _state["items"]:
		if _may_see(viewer, event, context):
			rows.append(_summary(event, viewer))
	rows.sort_custom(func(a, b): return float(a["starts_at"]) < float(b["starts_at"]))
	return {"code": 200, "body": {"ok": true, "events": rows.slice(0, LIST_LIMIT)}}


## Creates an event owned by the viewer.
func _create(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var title := _text(body.get("title"), MAX_TITLE_CHARS)
	if title.is_empty() or _bad_text(body.get("title")) or str(body.get("title")).strip_edges().length() > MAX_TITLE_CHARS:
		return _fail(400, "The title must be text of 1 to %d characters." % MAX_TITLE_CHARS)
	if _bad_text(body.get("description", "")) or str(body.get("description", "")).strip_edges().length() > MAX_DESCRIPTION_CHARS:
		return _fail(400, "The description must be text of up to %d characters." % MAX_DESCRIPTION_CHARS)
	var visibility = body.get("visibility", "public")
	if typeof(visibility) != TYPE_STRING or visibility not in VISIBILITIES:
		return _fail(400, "Visibility must be public or friends.")
	var starts = body.get("starts_at")
	var now := Time.get_unix_time_from_system()
	if typeof(starts) not in [TYPE_INT, TYPE_FLOAT] or float(starts) < now + MIN_LEAD_SECONDS or float(starts) > now + MAX_LEAD_SECONDS:
		return _fail(400, "Choose a start time between a minute and a year from now.")
	_forget_ended()
	if _state["items"].size() >= MAX_EVENTS:
		return _fail(409, "There are too many events already.")
	var active := 0
	for event in _state["items"]:
		if event["owner"] == viewer:
			active += 1
	if active >= max_active_per_player:
		return _fail(409, "You can have %d upcoming events." % max_active_per_player)
	# The daily limit is counted only after the request is known to be valid.
	if not context["rate"].call("events-create:" + viewer, CREATES_PER_DAY, 86400):
		return _fail(429, "You can create %d events a day." % CREATES_PER_DAY)
	_state["seq"] += 1
	var event := {
		"id": "e%d" % _state["seq"], "title": title, "description": str(body.get("description", "")).strip_edges(),
		"owner": viewer, "visibility": visibility, "starts_at": floorf(float(starts)),
		"going": [viewer], "maybe": [], "created_at": now,
	}
	_state["items"].append(event)
	return _commit({"ok": true, "event": _summary(event, viewer)})


## Records the viewer's answer. "no" removes any earlier answer.
func _answer(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var event := _find(_text(body.get("id"), 20))
	if event.is_empty() or not _may_see(viewer, event, context):
		return _fail(404, "Event not found.")
	var answer = body.get("answer")
	if typeof(answer) != TYPE_STRING or answer not in ANSWERS:
		return _fail(400, "Answer going, maybe or no.")
	var was_going: bool = viewer in event["going"]
	if event["going"].size() + event["maybe"].size() >= MAX_ATTENDEES and viewer not in event["going"] and viewer not in event["maybe"]:
		return _fail(409, "This event is full.")
	event["going"].erase(viewer)
	event["maybe"].erase(viewer)
	if answer == "going":
		event["going"].append(viewer)
	elif answer == "maybe":
		event["maybe"].append(viewer)
	var reply := _commit({"ok": true, "event": _summary(event, viewer)})
	if reply["code"] == 200 and answer == "going" and not was_going and event["owner"] != viewer:
		_events.publish("notify.send", {"to": event["owner"], "kind": "event", "text": "%s is going to %s." % [viewer, event["title"]], "target": "events"})
	return reply


## The creator, or a moderator, cancels (deletes) an event.
func _cancel(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var event := _find(_text(body.get("id"), 20))
	var moderator: bool = "content.moderate" in context["permissions"]
	if event.is_empty() or (event["owner"] != viewer and not moderator):
		return _fail(404, "Event not found.")
	_state["items"].erase(event)
	return _commit({"ok": true})


# --- helpers ----------------------------------------------------------------

## Saves all events and builds the reply. When saving fails the saved copy is loaded again,
## so memory and disk agree.
func _commit(reply: Dictionary) -> Dictionary:
	if _documents.write_document("events", _state):
		return {"code": 200, "body": reply}
	_reload()
	return _fail(503, "That change could not be saved.")


## Reads the saved events, replacing what is in memory. False when storage cannot be read.
func _reload() -> bool:
	var loaded: Dictionary = _documents.read_document("events", {"v": 1, "seq": 0, "items": []})
	if not loaded.get("ok", false) or typeof(loaded["data"].get("items")) != TYPE_ARRAY:
		return false
	_state = {"v": 1, "seq": int(loaded["data"].get("seq", 0)), "items": []}
	for saved in loaded["data"]["items"]:
		var event := _repaired(saved)
		if not event.is_empty():
			_state["items"].append(event)
	return true


## Deletes events that started more than ENDED_GRACE_SECONDS ago. Saves only when something went.
func _forget_ended() -> void:
	var cutoff := Time.get_unix_time_from_system() - ENDED_GRACE_SECONDS
	var kept: Array = _state["items"].filter(func(event: Dictionary) -> bool: return float(event["starts_at"]) >= cutoff)
	if kept.size() != _state["items"].size():
		_state["items"] = kept
		_documents.write_document("events", _state)


## True when the viewer may see the event: not blocked with the creator, and either the event
## is public or the viewer is the creator or the creator's friend.
func _may_see(viewer: String, event: Dictionary, context: Dictionary) -> bool:
	if viewer == event["owner"]:
		return true
	if _api.is_blocked(viewer, event["owner"]):
		return false
	return event["visibility"] == "public" or event["owner"] in context["friends"]


## What a viewer sees of an event: counts and their own answer, not who is coming.
func _summary(event: Dictionary, viewer: String) -> Dictionary:
	var mine := "going" if viewer in event["going"] else ("maybe" if viewer in event["maybe"] else "")
	return {
		"id": event["id"], "title": event["title"], "description": event["description"],
		"owner": event["owner"], "visibility": event["visibility"], "starts_at": event["starts_at"],
		"going": event["going"].size(), "maybe": event["maybe"].size(), "mine": mine, "is_owner": event["owner"] == viewer,
	}


## The event with this id, or an empty dictionary.
func _find(id: String) -> Dictionary:
	for event in _state["items"]:
		if event["id"] == id:
			return event
	return {}


## A saved event with every field the right type, or {} when it is too damaged to use.
func _repaired(saved) -> Dictionary:
	if typeof(saved) != TYPE_DICTIONARY:
		return {}
	for key in ["id", "title", "description", "owner", "visibility"]:
		if typeof(saved.get(key)) != TYPE_STRING:
			return {}
	if saved["visibility"] not in VISIBILITIES or typeof(saved.get("starts_at")) not in [TYPE_INT, TYPE_FLOAT]:
		return {}
	var event := {"id": saved["id"], "title": saved["title"], "description": saved["description"], "owner": saved["owner"],
		"visibility": saved["visibility"], "starts_at": float(saved["starts_at"]), "created_at": float(saved.get("created_at", 0))}
	for key in ["going", "maybe"]:
		event[key] = []
		for name in saved.get(key, []) if typeof(saved.get(key)) == TYPE_ARRAY else []:
			if typeof(name) == TYPE_STRING and name not in event[key]:
				event[key].append(name)
	return event


## Trimmed text of at most `limit` characters, or "" when the value is not clean text.
func _text(value, limit: int) -> String:
	if _bad_text(value):
		return ""
	return str(value).strip_edges().left(limit)


## True when the value is not text or holds forbidden characters. Empty text is allowed.
func _bad_text(value) -> bool:
	return typeof(value) != TYPE_STRING or _forbidden_chars.search(value.strip_edges()) != null


## An error reply in the shape the router expects.
func _fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}
