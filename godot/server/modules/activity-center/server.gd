extends RefCounted
## Activity Center: posts, screenshots, comments and replies, reactions and sharing preferences.
##
## Accounts and identity stay core-owned. One document ("feed") holds the posts and a
## second ("reports") holds reports for moderators. Rules enforced here:
##   - Only the author edits a post; the author or a moderator deletes it.
##   - A comment can be deleted by its author, the post's author or a moderator.
##   - Blocked players neither see nor reply to each other (the context's `is_blocked`).
##   - Spam limits per player come from the context's `rate` function when it is provided.
##   - Game milestones (kinds other than "post") can only come from `record_activity`,
##     which trusted server providers call; no route accepts them.

const KINDS := ["post", "announcement", "achievement", "pvp", "rare_item", "pet", "guild", "progression"]
const VISIBILITIES := ["friends", "public"]
const MAX_POST_CHARS := 4000
const MAX_COMMENT_CHARS := 1000
const MAX_COMMENTS_PER_POST := 300
const MAX_POSTS_KEPT := 5000
const MAX_REPORTS := 1000
const MAX_REASON_CHARS := 200
const FEED_LIMIT := 50
## Action -> [allowed count, window in seconds], per player.
const LIMITS := {
	"post": [10, 3600],
	"edit": [30, 3600],
	"comment": [30, 3600],
	"react": [120, 3600],
	"report": [10, 3600],
	"delete": [60, 3600],
}

var directory := ""
var state: Dictionary = {"version": 1, "posts": [], "preferences": {}}
var ready := false
var storage


func initialize(data_directory: String, store = null) -> bool:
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


func handle(method: String, route: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not ready:
		return result(503, {"error": "Activity storage unavailable."})
	var path: String = route.get_slice("?", 0)
	var viewer: String = str(context.viewer)
	if method == "GET":
		match path:
			"/v1/activity/feed": return _feed(route, viewer, context)
			"/v1/activity/image": return _image(route, context)
			"/v1/activity/reports": return _reports(context)
		return result(404, {"error": "Activity route not found."})
	if method != "POST":
		return result(404, {"error": "Activity route not found."})
	var before: Dictionary = state.duplicate(true)
	var outcome: Dictionary = _change(path, body, viewer, context)
	if outcome.has("code"):
		return outcome
	if not _save():
		state = before
		return result(503, {"error": "Could not persist activity. Try again."})
	return result(200, {"preferences": _preferences_of(viewer)})


## Applies one POST. Returns an error result, or an empty dictionary when state changed.
func _change(path: String, body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	match path:
		"/v1/activity/preferences": return _set_preferences(body, viewer)
		"/v1/activity/posts": return _create_post(body, viewer, context)
		"/v1/activity/edit": return _edit_post(body, viewer, context)
		"/v1/activity/delete": return _delete_post(body, viewer, context)
		"/v1/activity/react": return _react(body, viewer, context)
		"/v1/activity/comment": return _comment(body, viewer, context)
		"/v1/activity/comment/delete": return _delete_comment(body, viewer, context)
		"/v1/activity/report": return _report(body, viewer, context)
		"/v1/activity/reports/resolve": return _resolve_report(body, context)
	return result(404, {"error": "Activity route not found."})


# --- reading ----------------------------------------------------------------

func _feed(route: String, viewer: String, context: Dictionary) -> Dictionary:
	var filter := "all"
	if route.contains("filter="):
		filter = route.get_slice("filter=", 1).get_slice("&", 0)
	if filter not in ["all", "friends", "games", "posts"]:
		return result(400, {"error": "Invalid activity filter."})
	var visible: Array = []
	for item in state.posts:
		if not _can_view(item, context):
			continue
		if filter == "friends" and item.author not in context.friends:
			continue
		if filter == "games" and item.kind in ["post", "announcement"]:
			continue
		if filter == "posts" and item.kind != "post":
			continue
		visible.append(_public_item(item, context))
	visible.sort_custom(func(a, b): return float(a.created_at) > float(b.created_at))
	return result(200, {"activities": visible.slice(0, FEED_LIMIT), "preferences": _preferences_of(viewer)})


## A post as a viewer sees it: no image bytes, and no comments from blocked players.
func _public_item(item: Dictionary, context: Dictionary) -> Dictionary:
	var shown: Dictionary = item.duplicate(true)
	shown.erase("image")
	var comments: Array = []
	for comment in shown.comments:
		if not _is_blocked_with(str(comment.author), context):
			comments.append(comment)
	shown["comments"] = comments
	return shown


func _image(route: String, context: Dictionary) -> Dictionary:
	var item: Dictionary = _find(route.get_slice("id=", 1).get_slice("&", 0))
	if item.is_empty() or not _can_view(item, context) or not item.get("has_image", false):
		return result(404, {"error": "Screenshot unavailable."})
	return result(200, {"image": {"id": item.id, "data": item.image}})


func _reports(context: Dictionary) -> Dictionary:
	if not _is_moderator(context):
		return result(403, {"error": "You do not have permission to do that."})
	var loaded: Dictionary = storage.read_document("reports", {"version": 1, "items": []})
	if not loaded.get("ok", false):
		return result(503, {"error": "Reports are unavailable. Try again."})
	return result(200, {"reports": loaded.data.items})


# --- writing ----------------------------------------------------------------

func _set_preferences(body: Dictionary, viewer: String) -> Dictionary:
	var visibility: String = str(body.get("visibility", "friends"))
	if visibility not in VISIBILITIES or not body.get("automatic", false) is bool:
		return result(400, {"error": "Invalid sharing preferences."})
	state.preferences[viewer] = {"visibility": visibility, "automatic": body.get("automatic", false)}
	return {}


func _create_post(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("post", viewer, context):
		return result(429, {"error": "You are posting too fast. Try again later."})
	var text: String = _text(body.get("body", ""))
	var image: String = _text(body.get("image", ""))
	var visibility: String = _text(body.get("visibility", "friends"))
	if text.length() > MAX_POST_CHARS or (text.is_empty() and image.is_empty()) or visibility not in VISIBILITIES:
		return result(400, {"error": "Write a post up to 4,000 characters and choose Friends or Public."})
	if body.has("kind") and str(body.kind) != "post":
		return result(403, {"error": "Game accomplishments must come from a trusted server module."})
	if not image.is_empty() and not _valid_png(image):
		return result(400, {"error": "Use a PNG screenshot up to 512 KiB and 2048×2048 pixels."})
	state.posts.append({
		"id": _new_id(), "author": viewer, "kind": "post", "body": text, "title": "",
		"visibility": visibility, "created_at": Time.get_unix_time_from_system(),
		"comments": [], "reactions": [], "has_image": not image.is_empty(), "image": image,
	})
	while state.posts.size() > MAX_POSTS_KEPT:
		state.posts.pop_front()
	return {}


## The author changes the words or who can see a post. Screenshots and game milestones stay as they are.
func _edit_post(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("edit", viewer, context):
		return result(429, {"error": "You are editing too fast. Try again later."})
	var item: Dictionary = _find(_text(body.get("id", "")))
	if item.is_empty() or item.author != viewer or item.kind != "post":
		return result(404, {"error": "Activity not found."})
	var text: String = _text(body.get("body", item.body))
	var visibility: String = _text(body.get("visibility", item.visibility))
	if text.length() > MAX_POST_CHARS or (text.is_empty() and not item.get("has_image", false)) or visibility not in VISIBILITIES:
		return result(400, {"error": "Write a post up to 4,000 characters and choose Friends or Public."})
	item["body"] = text
	item["visibility"] = visibility
	item["edited_at"] = Time.get_unix_time_from_system()
	return {}


func _delete_post(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("delete", viewer, context):
		return result(429, {"error": "Too many deletions. Try again later."})
	var item: Dictionary = _find(_text(body.get("id", "")))
	if item.is_empty() or not _can_view(item, context):
		return result(404, {"error": "Activity not found."})
	if item.author != viewer and not _is_moderator(context):
		return result(404, {"error": "Activity not found."})
	state.posts.erase(item)
	return {}


func _react(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("react", viewer, context):
		return result(429, {"error": "Too many reactions. Try again later."})
	var item: Dictionary = _find(_text(body.get("id", "")))
	if item.is_empty() or not _can_view(item, context):
		return result(404, {"error": "Activity not found."})
	if viewer in item.reactions:
		item.reactions.erase(viewer)
	else:
		item.reactions.append(viewer)
	return {}


## A comment, or a reply when `parent` names a comment. Replies stay one level deep:
## replying to a reply attaches to the top comment.
func _comment(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("comment", viewer, context):
		return result(429, {"error": "You are commenting too fast. Try again later."})
	var item: Dictionary = _find(_text(body.get("id", "")))
	if item.is_empty() or not _can_view(item, context):
		return result(404, {"error": "Activity not found."})
	var text: String = _text(body.get("body", ""))
	if text.is_empty() or text.length() > MAX_COMMENT_CHARS:
		return result(400, {"error": "Comment must contain 1–1,000 characters."})
	if item.comments.size() >= MAX_COMMENTS_PER_POST:
		return result(409, {"error": "This post has too many comments."})
	var parent_id := ""
	if body.has("parent"):
		var parent: Dictionary = _find_comment(item, _text(body.parent))
		if parent.is_empty() or parent.get("deleted", false) or _is_blocked_with(str(parent.author), context):
			return result(404, {"error": "Comment not found."})
		parent_id = str(parent.get("parent", "")) if str(parent.get("parent", "")) != "" else str(parent.id)
	item.comments.append({
		"id": _new_id(), "author": viewer, "body": text, "parent": parent_id,
		"deleted": false, "created_at": Time.get_unix_time_from_system(),
	})
	return {}


## Removes the words but keeps the slot, so replies underneath still make sense.
func _delete_comment(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("delete", viewer, context):
		return result(429, {"error": "Too many deletions. Try again later."})
	var item: Dictionary = _find(_text(body.get("id", "")))
	if item.is_empty() or not _can_view(item, context):
		return result(404, {"error": "Activity not found."})
	var comment: Dictionary = _find_comment(item, _text(body.get("comment_id", "")))
	if comment.is_empty() or comment.get("deleted", false):
		return result(404, {"error": "Comment not found."})
	var allowed: bool = viewer in [comment.author, item.author] or _is_moderator(context)
	if not allowed:
		return result(404, {"error": "Comment not found."})
	comment["body"] = ""
	comment["deleted"] = true
	return {}


## A report keeps a copy of the words, so staff can act even after the author deletes them.
func _report(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("report", viewer, context):
		return result(429, {"error": "Too many reports. Try again later."})
	var item: Dictionary = _find(_text(body.get("id", "")))
	if item.is_empty() or not _can_view(item, context):
		return result(404, {"error": "Activity not found."})
	var target: Dictionary = item
	var comment_id := ""
	if body.has("comment_id"):
		comment_id = _text(body.comment_id)
		target = _find_comment(item, comment_id)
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
		"id": _new_id(), "reporter": viewer, "accused": str(target.author), "post_id": item.id,
		"comment_id": comment_id, "body": str(target.body), "reason": _text(body.get("reason", "")).left(MAX_REASON_CHARS),
		"created_at": Time.get_unix_time_from_system(),
	})
	while items.size() > MAX_REPORTS:
		items.pop_front()
	if not storage.write_document("reports", loaded.data):
		return result(503, {"error": "Reports are unavailable. Try again."})
	return {}


## Moderators close a report, optionally removing what was reported.
func _resolve_report(body: Dictionary, context: Dictionary) -> Dictionary:
	if not _is_moderator(context):
		return result(403, {"error": "You do not have permission to do that."})
	var loaded: Dictionary = storage.read_document("reports", {"version": 1, "items": []})
	if not loaded.get("ok", false):
		return result(503, {"error": "Reports are unavailable. Try again."})
	var report: Dictionary = {}
	for existing in loaded.data.items:
		if existing.id == _text(body.get("report_id", "")):
			report = existing
	if report.is_empty():
		return result(404, {"error": "Report not found."})
	if body.get("remove_content", false) == true:
		var item: Dictionary = _find(str(report.post_id))
		if not item.is_empty():
			if report.comment_id == "":
				state.posts.erase(item)
			else:
				var comment: Dictionary = _find_comment(item, str(report.comment_id))
				if not comment.is_empty():
					comment["body"] = ""
					comment["deleted"] = true
	loaded.data.items.erase(report)
	if not storage.write_document("reports", loaded.data):
		return result(503, {"error": "Reports are unavailable. Try again."})
	return {}


## Trusted server providers record game milestones here. No public route reaches it.
func record_activity(author: String, kind: String, text: String, title: String = "", visibility: String = "friends") -> bool:
	if kind not in KINDS or kind == "post" or visibility not in VISIBILITIES:
		return false
	var prefs: Dictionary = state.preferences.get(author, {"automatic": false})
	if kind != "announcement" and not bool(prefs.get("automatic", false)):
		return false
	if kind != "announcement":
		visibility = str(prefs.get("visibility", "friends"))
	var before: Dictionary = state.duplicate(true)
	state.posts.append({
		"id": _new_id(), "author": author, "kind": kind, "body": text, "title": title,
		"visibility": visibility, "created_at": Time.get_unix_time_from_system(),
		"comments": [], "reactions": [], "has_image": false,
	})
	if not _save():
		state = before
		return false
	return true


# --- helpers ----------------------------------------------------------------

func _can_view(item: Dictionary, context: Dictionary) -> bool:
	if item.author != context.viewer and _is_blocked_with(str(item.author), context):
		return false
	return item.visibility == "public" or item.author == context.viewer or item.author in context.friends


func _is_blocked_with(other: String, context: Dictionary) -> bool:
	return other != context.viewer and context.has("is_blocked") and context.is_blocked.call(other)


func _is_moderator(context: Dictionary) -> bool:
	return "content.moderate" in context.get("permissions", [])


## Counts one action against the player's limit. Without a limiter (unit tests) it allows.
func _allow(action: String, viewer: String, context: Dictionary) -> bool:
	if not context.has("rate"):
		return true
	var limit: Array = LIMITS[action]
	return context.rate.call("activity-%s:%s" % [action, viewer], limit[0], limit[1])


## A string value trimmed, or "" when the field is not a string (numbers, lists, null...).
func _text(value) -> String:
	return value.strip_edges() if typeof(value) == TYPE_STRING else ""


func _preferences_of(viewer: String) -> Dictionary:
	return state.preferences.get(viewer, {"visibility": "friends", "automatic": false})


func _new_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


func _find(id: String) -> Dictionary:
	for item in state.posts:
		if item.id == id:
			return item
	return {}


func _find_comment(item: Dictionary, id: String) -> Dictionary:
	for comment in item.comments:
		if str(comment.get("id", "")) == id and id != "":
			return comment
	return {}


## Comments saved before replies existed had no id; give each one so it can be deleted or replied to.
func _give_legacy_comments_ids() -> void:
	for item in state.posts:
		for comment in item.comments:
			if not comment.has("id"):
				comment["id"] = _new_id()
				comment["parent"] = ""
				comment["deleted"] = false


func _valid_png(encoded:String) -> bool:
	if encoded.length()>700000: return false
	if encoded.length()%4!=0: return false
	var alphabet=RegEx.new(); alphabet.compile("^[A-Za-z0-9+/]*={0,2}$")
	if alphabet.search(encoded)==null: return false
	var bytes=Marshalls.base64_to_raw(encoded)
	if bytes.size()<24 or bytes.size()>524288 or bytes.slice(0,8)!=PackedByteArray([137,80,78,71,13,10,26,10]): return false
	var width=(int(bytes[16])<<24)|(int(bytes[17])<<16)|(int(bytes[18])<<8)|int(bytes[19])
	var height=(int(bytes[20])<<24)|(int(bytes[21])<<16)|(int(bytes[22])<<8)|int(bytes[23])
	if width<1 or height<1 or width>2048 or height>2048: return false
	var image=Image.new()
	return image.load_png_from_buffer(bytes)==OK

func _save() -> bool:
	return storage.write_document("feed", state)


func result(code: int, body: Dictionary) -> Dictionary:
	body["ok"] = code >= 200 and code < 300
	return {"code": code, "body": body}
