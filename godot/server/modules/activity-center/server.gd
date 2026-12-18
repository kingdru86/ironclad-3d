extends RefCounted
## Activity Center: the parent of the activity family. It owns the feed and the rules every part
## shares; the parts (sub-modules) add posts, comments and reactions, and feed filters.
##
## Accounts and identity stay core-owned. One document ("feed") holds the posts and a
## second ("reports") holds reports for moderators. The parent owns, and does on its own:
##   - the two documents: loading, repairing old data, and saving each change as one step. Every
##     POST runs on a copy of the state, which is restored if saving fails;
##   - reading the feed (GET /v1/activity/feed): the newest FEED_LIMIT posts the viewer may see;
##   - who may see what: blocked players neither see nor reply to each other (the context's
##     `is_blocked`); a post is seen by its author, their friends, or everyone when public;
##   - sharing preferences (POST /v1/activity/preferences) and trusted game milestones
##     (`record_activity`, which server providers call; no route accepts them);
##   - reports and their review by moderators ("content.moderate"): POST /v1/activity/report,
##     GET /v1/activity/reports and POST /v1/activity/reports/resolve;
##   - events: after a saved change it publishes what the parts queued ("activity.reacted",
##     "activity.commented" with {owner, by, post}); nothing here depends on who listens.
## With no parts the feed still shows milestones and announcements, and the posts already saved.
##
## Parts list "activity-center" under `requires` and reach the parent through the service
## "activity.feed" (this object). Each calls `register_part(id, part)` when it starts and
## `unregister_part(id)` when it stops. The parent asks the parts, and a part without one is skipped:
##   activity_routes() -> {"METHOD /path": Callable}  routes the part serves. A GET handler gets
##       (route, viewer, context, feed) and returns a reply; a POST handler gets
##       (body, viewer, context, feed) and returns {} when it changed the state, or an error reply.
##   activity_filters() -> {name: Callable(item, context) -> bool}  feed filters ("all" is built in).
## Parts never call each other. A route whose part is off answers 404 like any unknown route;
## a filter whose part is off is ignored and the whole feed is returned.

const KINDS := ["post", "announcement", "achievement", "pvp", "rare_item", "pet", "guild", "progression"]
const VISIBILITIES := ["friends", "public"]
const MAX_POST_CHARS := 4000
const MAX_POSTS_KEPT := 5000
const MAX_REPORTS := 1000
const MAX_REASON_CHARS := 200
const FEED_LIMIT := 50
const SERVICE := "activity.feed"
## Action -> [allowed count, window in seconds], per player, for the parent's own routes.
const LIMITS := {
	"report": [10, 3600],
}

var directory := ""
var state: Dictionary = {"version": 1, "posts": [], "preferences": {}}
var ready := false
var storage
## Registered parts as {id: object}, and the routes and filters they serve.
var parts := {}
var _routes := {}
var _filters := {}
## Events to publish once the current change has been saved: {topic, payload}.
var _pending_events: Array = []
## Control characters except tab and line breaks.
var _forbidden_chars := RegEx.new()


## Starts under the module host: opens the feed document and offers the "activity.feed" service.
func module_start(context: Dictionary) -> Variant:
	if not context.has("documents"):
		return "document storage could not be prepared"
	if not initialize(str(context.get("data_dir", "")), context["documents"]):
		return "the activity feed could not be read"
	context["services"].register("activity-center", SERVICE, self)
	return true


## Stops. The parts have already been stopped; the host removes the service.
func module_stop(_context: Dictionary) -> void:
	parts.clear()
	_routes.clear()
	_filters.clear()


## Opens the feed document. False (and every route answers 503) when it cannot be read.
func initialize(data_directory: String, store = null) -> bool:
	_forbidden_chars.compile("[\\x01-\\x08\\x0B\\x0C\\x0E-\\x1F\\x7F]")
	directory = data_directory
	storage = store
	if storage == null:
		storage = preload("res://module_document_store.gd").new()
		if not storage.configure("activity-center", data_directory):
			return false
	var loaded: Dictionary = storage.read_document("feed", state)
	if not loaded.get("ok", false):
		return false
	state = loaded.data
	if state.get("version", 0) != 1 or not state.get("posts") is Array or not state.get("preferences") is Dictionary:
		return false
	_give_legacy_comments_ids()
	ready = true
	return true


## A part joins: its routes and filters become available.
func register_part(id: String, part: Object) -> void:
	parts[id] = part
	_rebuild()


## A part leaves: its routes answer 404 and its filters are ignored.
func unregister_part(id: String) -> void:
	if parts.erase(id):
		_rebuild()


## Routes one request. Every POST runs on a copy of the state, which is restored if saving fails.
func handle(method: String, route: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not ready:
		return result(503, {"error": "Activity storage unavailable."})
	var path: String = route.get_slice("?", 0)
	var viewer: String = str(context.viewer)
	if method == "GET":
		match path:
			"/v1/activity/feed": return _feed(route, viewer, context)
			"/v1/activity/reports": return _reports(context)
		if _routes.has("GET " + path):
			return _routes["GET " + path].call(route, viewer, context, self)
		return result(404, {"error": "Activity route not found."})
	if method != "POST":
		return result(404, {"error": "Activity route not found."})
	var before: Dictionary = state.duplicate(true)
	_pending_events.clear()
	var outcome: Dictionary = _change(path, body, viewer, context)
	if outcome.has("code"):
		state = before
		_pending_events.clear()
		return outcome
	if not _save():
		state = before
		return result(503, {"error": "Could not persist activity. Try again."})
	_publish_pending(context)
	return result(200, {"preferences": preferences_of(viewer)})


## Queues an event to publish once the current change has been saved.
func publish(topic: String, payload: Dictionary) -> void:
	_pending_events.append({"topic": topic, "payload": payload})


## Tells other modules (such as notifications) what happened, but only after the change was
## saved, so nobody is told about something that was rolled back.
func _publish_pending(context: Dictionary) -> void:
	var events = context.get("events")
	if events == null:
		return
	for event in _pending_events:
		events.publish(event["topic"], event["payload"])
	_pending_events.clear()


## Applies one POST. Returns an error result, or an empty dictionary when state changed.
func _change(path: String, body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	match path:
		"/v1/activity/preferences": return _set_preferences(body, viewer)
		"/v1/activity/report": return _report(body, viewer, context)
		"/v1/activity/reports/resolve": return _resolve_report(body, context)
	if _routes.has("POST " + path):
		return _routes["POST " + path].call(body, viewer, context, self)
	return result(404, {"error": "Activity route not found."})


# --- reading ----------------------------------------------------------------

## The newest FEED_LIMIT posts the viewer may see, newest first. `filter` is "all" or one a part offers.
func _feed(route: String, viewer: String, context: Dictionary) -> Dictionary:
	var filter := "all"
	if route.contains("filter="):
		filter = route.get_slice("filter=", 1).get_slice("&", 0)
	var keep := Callable()
	if filter != "all" and not _filters.is_empty():
		if not _filters.has(filter):
			return result(400, {"error": "Invalid activity filter."})
		keep = _filters[filter]
	var matching: Array = []
	for item in state.posts:
		if not can_view(item, context):
			continue
		if keep.is_valid() and not keep.call(item, context):
			continue
		matching.append(item)
	matching.sort_custom(func(a, b): return float(a.created_at) > float(b.created_at))
	# Only the posts that are returned are copied, not every post the viewer could see.
	var shown: Array = []
	for item in matching.slice(0, FEED_LIMIT):
		shown.append(_public_item(item, context))
	return result(200, {"activities": shown, "preferences": preferences_of(viewer)})


## A post as a viewer sees it: no image bytes, and no comments from blocked players.
func _public_item(item: Dictionary, context: Dictionary) -> Dictionary:
	var shown: Dictionary = item.duplicate(true)
	shown.erase("image")
	var comments: Array = []
	for comment in shown.comments:
		if not is_blocked_with(str(comment.author), context):
			comments.append(comment)
	shown["comments"] = comments
	return shown


## The open reports. Moderators only.
func _reports(context: Dictionary) -> Dictionary:
	if not is_moderator(context):
		return result(403, {"error": "You do not have permission to do that."})
	var loaded: Dictionary = storage.read_document("reports", {"version": 1, "items": []})
	if not loaded.get("ok", false):
		return result(503, {"error": "Reports are unavailable. Try again."})
	return result(200, {"reports": loaded.data.items})


# --- writing ----------------------------------------------------------------

## Stores the viewer's sharing choice: who sees automatic milestones and whether they are posted.
func _set_preferences(body: Dictionary, viewer: String) -> Dictionary:
	var visibility: String = str(body.get("visibility", "friends"))
	if visibility not in VISIBILITIES or not body.get("automatic", false) is bool:
		return result(400, {"error": "Invalid sharing preferences."})
	state.preferences[viewer] = {"visibility": visibility, "automatic": body.get("automatic", false)}
	return {}


## A report keeps a copy of the words, so staff can act even after the author deletes them.
func _report(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not allow("report", LIMITS["report"], viewer, context):
		return result(429, {"error": "Too many reports. Try again later."})
	var item: Dictionary = find(text(body.get("id", "")))
	if item.is_empty() or not can_view(item, context):
		return result(404, {"error": "Activity not found."})
	var target: Dictionary = item
	var comment_id := ""
	if body.has("comment_id"):
		comment_id = text(body.comment_id)
		target = find_comment(item, comment_id)
		if target.is_empty() or target.get("deleted", false):
			return result(404, {"error": "Comment not found."})
	if str(target.author) == viewer:
		return result(400, {"error": "You cannot report your own content."})
	var loaded: Dictionary = storage.read_document("reports", {"version": 1, "items": []})
	if not loaded.get("ok", false):
		return result(503, {"error": "Reports are unavailable. Try again."})
	var items: Array = loaded.data.items
	for existing in items:
		if existing.reporter == viewer and existing.post_id == item.id and existing.comment_id == comment_id:
			return {}
	items.append({
		"id": new_id(), "reporter": viewer, "accused": str(target.author), "post_id": item.id,
		"comment_id": comment_id, "body": str(target.body), "reason": text(body.get("reason", "")).left(MAX_REASON_CHARS),
		"created_at": Time.get_unix_time_from_system(),
	})
	while items.size() > MAX_REPORTS:
		items.pop_front()
	if not storage.write_document("reports", loaded.data):
		return result(503, {"error": "Reports are unavailable. Try again."})
	return {}


## Moderators close a report, optionally removing what was reported.
func _resolve_report(body: Dictionary, context: Dictionary) -> Dictionary:
	if not is_moderator(context):
		return result(403, {"error": "You do not have permission to do that."})
	var loaded: Dictionary = storage.read_document("reports", {"version": 1, "items": []})
	if not loaded.get("ok", false):
		return result(503, {"error": "Reports are unavailable. Try again."})
	var report: Dictionary = {}
	for existing in loaded.data.items:
		if existing.id == text(body.get("report_id", "")):
			report = existing
	if report.is_empty():
		return result(404, {"error": "Report not found."})
	if body.get("remove_content", false) == true:
		var item: Dictionary = find(str(report.post_id))
		if not item.is_empty():
			if report.comment_id == "":
				state.posts.erase(item)
			else:
				var comment: Dictionary = find_comment(item, str(report.comment_id))
				if not comment.is_empty():
					comment["body"] = ""
					comment["deleted"] = true
	loaded.data.items.erase(report)
	if not storage.write_document("reports", loaded.data):
		return result(503, {"error": "Reports are unavailable. Try again."})
	return {}


## Trusted server providers record game milestones here. No public route reaches it.
## Returns false when the kind or visibility is unknown, the player has not turned on
## automatic sharing (announcements ignore that), or saving failed.
func record_activity(author: String, kind: String, body_text: String, title: String = "", visibility: String = "friends") -> bool:
	if kind not in KINDS or kind == "post" or visibility not in VISIBILITIES:
		return false
	body_text = body_text.left(MAX_POST_CHARS)
	title = title.left(MAX_REASON_CHARS)
	var prefs: Dictionary = state.preferences.get(author, {"automatic": false})
	if kind != "announcement" and not bool(prefs.get("automatic", false)):
		return false
	if kind != "announcement":
		visibility = str(prefs.get("visibility", "friends"))
	var before: Dictionary = state.duplicate(true)
	state.posts.append({
		"id": new_id(), "author": author, "kind": kind, "body": body_text, "title": title,
		"visibility": visibility, "created_at": Time.get_unix_time_from_system(),
		"comments": [], "reactions": [], "has_image": false,
	})
	if not _save():
		state = before
		return false
	return true


# --- shared rules, used by the parts ------------------------------------------

## True when the viewer may see this post: not blocked, and public, their own, or from a friend.
func can_view(item: Dictionary, context: Dictionary) -> bool:
	if item.author != context.viewer and is_blocked_with(str(item.author), context):
		return false
	return item.visibility == "public" or item.author == context.viewer or item.author in context.friends


## True when the viewer and `other` have blocked each other in either direction.
func is_blocked_with(other: String, context: Dictionary) -> bool:
	return other != context.viewer and context.has("is_blocked") and context.is_blocked.call(other)


## True when the viewer holds the "content.moderate" permission.
func is_moderator(context: Dictionary) -> bool:
	return "content.moderate" in context.get("permissions", [])


## Counts one action against the player's limit ([count, seconds]). Without a limiter (unit tests) it allows.
func allow(action: String, limit: Array, viewer: String, context: Dictionary) -> bool:
	if not context.has("rate"):
		return true
	return context.rate.call("activity-%s:%s" % [action, viewer], limit[0], limit[1])


## A string value trimmed, or "" when the field is not a string (numbers, lists, null...).
func text(value) -> String:
	return value.strip_edges() if typeof(value) == TYPE_STRING else ""


## True when the value is text that holds a forbidden control character. Such text is rejected,
## not cleaned; tabs and line breaks (including Windows CRLF) are allowed.
func has_forbidden_chars(value) -> bool:
	return typeof(value) == TYPE_STRING and _forbidden_chars.search(value) != null


## The viewer's saved sharing choice, or the default (friends only, nothing automatic).
func preferences_of(viewer: String) -> Dictionary:
	return state.preferences.get(viewer, {"visibility": "friends", "automatic": false})


## A random 32-character hexadecimal id.
func new_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


## The post with this id, or an empty dictionary.
func find(id: String) -> Dictionary:
	for item in state.posts:
		if item.id == id:
			return item
	return {}


## The comment with this id on this post, or an empty dictionary. An empty id never matches.
func find_comment(item: Dictionary, id: String) -> Dictionary:
	for comment in item.comments:
		if str(comment.get("id", "")) == id and id != "":
			return comment
	return {}


## A reply in the shape the router expects; "ok" is true for 2xx codes.
func result(code: int, body: Dictionary) -> Dictionary:
	body["ok"] = code >= 200 and code < 300
	return {"code": code, "body": body}


# --- private ------------------------------------------------------------------

## Collects the parts' routes and filters. The parent's own routes cannot be taken over.
func _rebuild() -> void:
	_routes.clear()
	_filters.clear()
	for id in parts:
		var part: Object = parts[id]
		if part.has_method("activity_routes"):
			var offered: Dictionary = part.activity_routes()
			for key in offered:
				if not _routes.has(key):
					_routes[key] = offered[key]
		if part.has_method("activity_filters"):
			var filters: Dictionary = part.activity_filters()
			for name in filters:
				if name != "all" and not _filters.has(name):
					_filters[name] = filters[name]


## Comments saved before replies existed had no id; give each one so it can be deleted or replied to.
func _give_legacy_comments_ids() -> void:
	for item in state.posts:
		for comment in item.comments:
			if not comment.has("id"):
				comment["id"] = new_id()
				comment["parent"] = ""
				comment["deleted"] = false


## Writes the feed document. False when storage refused the write.
func _save() -> bool:
	return storage.write_document("feed", state)
