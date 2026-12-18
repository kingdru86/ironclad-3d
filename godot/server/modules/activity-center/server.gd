extends RefCounted
## Activity Center: posts, screenshots, comments and replies, reactions and sharing preferences.
##
## Accounts and identity stay core-owned. One document ("feed") holds the posts, a
## second ("reports") holds reports for moderators, and each screenshot has a document of
## its own ("img_" + the post id), so changing the feed never rewrites picture data.
## Rules enforced here:
##   - Only the author edits a post. The author deletes it, and so can a moderator
##     ("content.moderate") even for a post that the moderator could not otherwise see.
##   - A comment can be deleted by its author, the post's author or a moderator.
##   - Blocked players neither see nor reply to each other (the context's `is_blocked`):
##     their posts, comments and reactions are left out of each other's feeds.
##   - Spam limits per player come from the context's `rate` function when it is provided.
##   - Post, comment and report-reason text holding a control character or a
##     text-direction override is rejected, not cleaned. Tabs and line breaks (including
##     Windows CRLF) are allowed in posts and comments.
##   - Reading the feed and fetching screenshots are rate limited too, because a
##     screenshot reply can be about 700 KB.
##   - Game milestones (kinds other than "post") can only come from `record_activity`,
##     which trusted server providers call; no route accepts them.
##   - Screenshots are PNG files checked for size and content. Only the newest
##     MAX_IMAGES_KEPT screenshots are kept; older posts stay but lose their picture.
##   - A screenshot document is removed when its post is deleted or loses its picture.
##     The post ids waiting for that removal are saved in the feed ("image_removals") and
##     retried after every feed save and on start, until removal succeeds.
##   - Feeds saved before screenshots had their own documents kept each picture inline
##     ("image"). On start those are copied into their own documents first and the slimmer
##     feed is saved after; if any write fails the old feed stays as it was and the module
##     does not start, so no picture is lost.

const KINDS := ["post", "announcement", "achievement", "pvp", "rare_item", "pet", "guild", "progression"]
const VISIBILITIES := ["friends", "public"]
const MAX_POST_CHARS := 4000
const MAX_COMMENT_CHARS := 1000
const MAX_COMMENTS_PER_POST := 300
const MAX_POSTS_KEPT := 5000
## Caps the stored picture data at about MAX_IMAGES_KEPT x 700 KB (about 210 MB of
## base64 text), one document per screenshot. The feed document holds only `has_image`
## and is rewritten on every POST that changes it; reports and screenshots are kept in
## their own documents and do not rewrite the feed.
const MAX_IMAGES_KEPT := 300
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
	"preferences": [30, 3600],
	"feed": [120, 60],
	"image": [120, 60],
}

var directory := ""
var state: Dictionary = {"version": 1, "posts": [], "preferences": {}, "image_removals": []}
var ready := false
var storage
## Matches C0 control characters except tab (U+0009), line feed (U+000A) and carriage
## return (U+000D); DEL; C1 control characters (U+0080 to U+009F); and the invisible
## text-direction overrides U+202A to U+202E and U+2066 to U+2069.
var _forbidden_chars := RegEx.new()


## Opens the feed document, moves inline screenshots of an older feed into their own
## documents and retries pending screenshot removals. False (and every route answers 503)
## when the feed cannot be read or the inline screenshots cannot be moved.
func initialize(data_directory: String, store = null) -> bool:
	_forbidden_chars.compile("[\\x01-\\x08\\x0B\\x0C\\x0E-\\x1F\\x7F-\\x9F\\x{202A}-\\x{202E}\\x{2066}-\\x{2069}]")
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
	if not state.has("image_removals"):
		state["image_removals"] = []
	if not state.image_removals is Array:
		return false
	_give_legacy_comments_ids()
	if not _move_inline_images():
		return false
	_remove_pending_images()
	ready = true
	return true


## Routes one request. Before a POST changes anything the state is copied. The copy is put
## back when the POST is refused or the feed cannot be saved, so memory never holds a change
## that is not on disk. A POST that already answered with a code (an error, or a 200 for
## work that did not change the feed, such as a report, or that saved the feed itself, such
## as a new post) is returned without saving the feed again.
func handle(method: String, route: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not ready:
		return result(503, {"error": "Activity storage unavailable."})
	var path: String = route.get_slice("?", 0)
	var viewer: String = str(context.viewer)
	if method == "GET":
		match path:
			"/v1/activity/feed": return _feed(route, viewer, context)
			"/v1/activity/image": return _image(route, viewer, context)
			"/v1/activity/reports": return _reports(context)
		return result(404, {"error": "Activity route not found."})
	if method != "POST":
		return result(404, {"error": "Activity route not found."})
	var before: Dictionary = state.duplicate(true)
	var outcome: Dictionary = _change(path, body, viewer, context)
	if outcome.has("code"):
		# "feed_saved" marks an error that came after the feed was already written.
		if not outcome["body"].get("ok", false) and not outcome.get("feed_saved", false):
			state = before
		outcome.erase("feed_saved")
		return outcome
	if not _save():
		state = before
		return result(503, {"error": "Could not persist activity. Try again."})
	return result(200, {"preferences": _preferences_of(viewer)})


## Applies one POST. Returns an empty dictionary when the feed changed and must be saved,
## or a finished result (an error, or a success that needs no further feed save).
func _change(path: String, body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	match path:
		"/v1/activity/preferences": return _set_preferences(body, viewer, context)
		"/v1/activity/posts": return _create_post(body, viewer, context)
		"/v1/activity/edit": return _edit_post(body, viewer, context)
		"/v1/activity/delete": return _delete_post(body, viewer, context)
		"/v1/activity/react": return _react(body, viewer, context)
		"/v1/activity/comment": return _comment(body, viewer, context)
		"/v1/activity/comment/delete": return _delete_comment(body, viewer, context)
		"/v1/activity/report": return _report(body, viewer, context)
		"/v1/activity/reports/resolve": return _resolve_report(body, viewer, context)
	return result(404, {"error": "Activity route not found."})


# --- reading ----------------------------------------------------------------

## The newest FEED_LIMIT posts the viewer may see, newest first. `filter` is all, friends, games or posts.
func _feed(route: String, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("feed", viewer, context):
		return result(429, {"error": "You are refreshing too fast."})
	var filter := "all"
	if route.contains("filter="):
		filter = route.get_slice("filter=", 1).get_slice("&", 0)
	if filter not in ["all", "friends", "games", "posts"]:
		return result(400, {"error": "Invalid activity filter."})
	var matching: Array = []
	for item in state.posts:
		if not _can_view(item, context):
			continue
		if filter == "friends" and item.author not in context.friends:
			continue
		if filter == "games" and item.kind in ["post", "announcement"]:
			continue
		if filter == "posts" and item.kind != "post":
			continue
		matching.append(item)
	matching.sort_custom(func(a, b): return float(a.created_at) > float(b.created_at))
	# Only the posts that are returned are copied, not every post the viewer could see.
	var shown: Array = []
	for item in matching.slice(0, FEED_LIMIT):
		shown.append(_public_item(item, context))
	return result(200, {"activities": shown, "preferences": _preferences_of(viewer)})


## A post as a viewer sees it: no comments or reactions from players the viewer has
## blocked or was blocked by. The feed holds no screenshot data; `_image` serves it.
func _public_item(item: Dictionary, context: Dictionary) -> Dictionary:
	var shown: Dictionary = item.duplicate(true)
	var comments: Array = []
	for comment in shown.comments:
		if not _is_blocked_with(str(comment.author), context):
			comments.append(comment)
	shown["comments"] = comments
	shown["reactions"] = shown.reactions.filter(func(name): return not _is_blocked_with(str(name), context))
	return shown


## One screenshot's base64 data, read from its own document, if the viewer may see the
## post it belongs to.
func _image(route: String, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("image", viewer, context):
		return result(429, {"error": "You are loading screenshots too fast."})
	var item: Dictionary = _find(route.get_slice("id=", 1).get_slice("&", 0))
	if item.is_empty() or not _can_view(item, context) or not item.get("has_image", false):
		return result(404, {"error": "Screenshot unavailable."})
	var loaded: Dictionary = storage.read_document(_image_key(str(item.id)), {})
	if not loaded.get("ok", false):
		return result(503, {"error": "Screenshot storage unavailable. Try again."})
	var data = loaded.data.get("data", "")
	if typeof(data) != TYPE_STRING or data == "":
		return result(404, {"error": "Screenshot unavailable."})
	return result(200, {"image": {"id": item.id, "data": data}})


## The open reports. Moderators only.
func _reports(context: Dictionary) -> Dictionary:
	if not _is_moderator(context):
		return result(403, {"error": "You do not have permission to do that."})
	var loaded: Dictionary = storage.read_document("reports", {"version": 1, "items": []})
	if not _reports_readable(loaded):
		return result(503, {"error": "Reports are unavailable. Try again."})
	return result(200, {"reports": loaded.data.items})


# --- writing ----------------------------------------------------------------

## Stores the viewer's sharing choice: who sees automatic milestones and whether they are
## posted. Rate limited, because each change rewrites the whole feed document.
func _set_preferences(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("preferences", viewer, context):
		return result(429, {"error": "You are changing your sharing settings too fast. Try again later."})
	var visibility: String = str(body.get("visibility", "friends"))
	if visibility not in VISIBILITIES or not body.get("automatic", false) is bool:
		return result(400, {"error": "Invalid sharing preferences."})
	state.preferences[viewer] = {"visibility": visibility, "automatic": body.get("automatic", false)}
	return {}


## Adds a player post (kind "post"), optionally with one PNG screenshot. The screenshot's
## document is written first and the feed second, so a saved post never points at a
## missing picture. If the feed cannot be saved the new screenshot document is removed
## again; should that removal fail too, the unused document stays in storage.
func _create_post(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("post", viewer, context):
		return result(429, {"error": "You are posting too fast. Try again later."})
	if _has_forbidden_chars(body.get("body", "")):
		return result(400, {"error": "That text contains characters that are not allowed."})
	var text: String = _text(body.get("body", ""))
	var image: String = _text(body.get("image", ""))
	var visibility: String = _text(body.get("visibility", "friends"))
	if text.length() > MAX_POST_CHARS or (text.is_empty() and image.is_empty()) or visibility not in VISIBILITIES:
		return result(400, {"error": "Write a post up to 4,000 characters and choose Friends or Public."})
	if body.has("kind") and str(body.kind) != "post":
		return result(403, {"error": "Game accomplishments must come from a trusted server module."})
	if not image.is_empty() and not _valid_png(image):
		return result(400, {"error": "Use a PNG screenshot up to 512 KiB and 2048×2048 pixels."})
	var id := _new_id()
	if not image.is_empty() and not storage.write_document(_image_key(id), {"data": image}):
		return result(503, {"error": "Could not persist activity. Try again."})
	state.posts.append({
		"id": id, "author": viewer, "kind": "post", "body": text, "title": "",
		"visibility": visibility, "created_at": Time.get_unix_time_from_system(),
		"comments": [], "reactions": [], "has_image": not image.is_empty(),
	})
	while state.posts.size() > MAX_POSTS_KEPT:
		_forget_image(state.posts.pop_front())
	_drop_oldest_images()
	if not _save():
		# `handle` puts the old state back because this answer is an error.
		if not image.is_empty():
			storage.delete_document(_image_key(id))
		return result(503, {"error": "Could not persist activity. Try again."})
	return result(200, {"preferences": _preferences_of(viewer)})


## The author changes the words or who can see a post. Screenshots and game milestones stay as they are.
func _edit_post(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("edit", viewer, context):
		return result(429, {"error": "You are editing too fast. Try again later."})
	var item: Dictionary = _find(_text(body.get("id", "")))
	if item.is_empty() or item.author != viewer or item.kind != "post":
		return result(404, {"error": "Activity not found."})
	if _has_forbidden_chars(body.get("body", "")):
		return result(400, {"error": "That text contains characters that are not allowed."})
	var text: String = _text(body.get("body", item.body))
	var visibility: String = _text(body.get("visibility", item.visibility))
	if text.length() > MAX_POST_CHARS or (text.is_empty() and not item.get("has_image", false)) or visibility not in VISIBILITIES:
		return result(400, {"error": "Write a post up to 4,000 characters and choose Friends or Public."})
	item["body"] = text
	item["visibility"] = visibility
	item["edited_at"] = Time.get_unix_time_from_system()
	return {}


## Removes a post with its comments and its screenshot. The author or a moderator may do
## this; anyone else gets the same answer as for a post that does not exist.
func _delete_post(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("delete", viewer, context):
		return result(429, {"error": "Too many deletions. Try again later."})
	var item: Dictionary = _find(_text(body.get("id", "")))
	if item.is_empty() or (item.author != viewer and not _is_moderator(context)):
		return result(404, {"error": "Activity not found."})
	state.posts.erase(item)
	_forget_image(item)
	return {}


## Adds the viewer's reaction to a post, or removes it when it is already there.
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
	if _has_forbidden_chars(body.get("body", "")):
		return result(400, {"error": "That text contains characters that are not allowed."})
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


## Blanks one comment but keeps its slot, so replies underneath still make sense.
## Allowed for the comment's author, the post's author and moderators.
func _delete_comment(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("delete", viewer, context):
		return result(429, {"error": "Too many deletions. Try again later."})
	var item: Dictionary = _find(_text(body.get("id", "")))
	if item.is_empty() or (not _can_view(item, context) and not _is_moderator(context)):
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
## Reporting the same post or comment again answers "ok" and stores nothing new. Only the
## "reports" document is written; the feed is not rewritten.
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
	if _has_forbidden_chars(body.get("reason", "")):
		return result(400, {"error": "That reason contains characters that are not allowed."})
	var loaded: Dictionary = storage.read_document("reports", {"version": 1, "items": []})
	if not _reports_readable(loaded):
		return result(503, {"error": "Reports are unavailable. Try again."})
	var items: Array = loaded.data.items
	for existing in items:
		if existing.reporter == viewer and existing.post_id == item.id and existing.comment_id == comment_id:
			return result(200, {"preferences": _preferences_of(viewer)})
	items.append({
		"id": _new_id(), "reporter": viewer, "accused": str(target.author), "post_id": item.id,
		"comment_id": comment_id, "body": str(target.body), "reason": _text(body.get("reason", "")).left(MAX_REASON_CHARS),
		"created_at": Time.get_unix_time_from_system(),
	})
	while items.size() > MAX_REPORTS:
		items.pop_front()
	if not storage.write_document("reports", loaded.data):
		return result(503, {"error": "Reports are unavailable. Try again."})
	return result(200, {"preferences": _preferences_of(viewer)})


## Moderators close a report, optionally removing what was reported. When content is
## removed the feed is saved first and the report closed second, so a failure never
## loses a report while the content stays. If closing the report then fails, the content
## is already gone and the report stays open; resolving it again closes it.
func _resolve_report(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _is_moderator(context):
		return result(403, {"error": "You do not have permission to do that."})
	var loaded: Dictionary = storage.read_document("reports", {"version": 1, "items": []})
	if not _reports_readable(loaded):
		return result(503, {"error": "Reports are unavailable. Try again."})
	var report: Dictionary = {}
	for existing in loaded.data.items:
		if existing.id == _text(body.get("report_id", "")):
			report = existing
	if report.is_empty():
		return result(404, {"error": "Report not found."})
	var feed_saved := false
	if body.get("remove_content", false) == true:
		var item: Dictionary = _find(str(report.post_id))
		if not item.is_empty():
			if report.comment_id == "":
				state.posts.erase(item)
				_forget_image(item)
			else:
				var comment: Dictionary = _find_comment(item, str(report.comment_id))
				if not comment.is_empty():
					comment["body"] = ""
					comment["deleted"] = true
			# `handle` puts the old state back when this returns an error.
			if not _save():
				return result(503, {"error": "Could not persist activity. Try again."})
			feed_saved = true
	loaded.data.items.erase(report)
	if not storage.write_document("reports", loaded.data):
		var failed := result(503, {"error": "Reports are unavailable. Try again."})
		# The removal is already on disk, so `handle` must keep it in memory too.
		failed["feed_saved"] = feed_saved
		return failed
	return result(200, {"preferences": _preferences_of(viewer)})


## Trusted server providers record game milestones here. No public route reaches it.
## Returns false when the kind or visibility is unknown, the player has not turned on
## automatic sharing (announcements ignore that), or saving failed.
func record_activity(author: String, kind: String, text: String, title: String = "", visibility: String = "friends") -> bool:
	if kind not in KINDS or kind == "post" or visibility not in VISIBILITIES:
		return false
	text = text.left(MAX_POST_CHARS)
	title = title.left(MAX_REASON_CHARS)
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

## True when the viewer may see this post: not blocked, and public, their own, or from a friend.
func _can_view(item: Dictionary, context: Dictionary) -> bool:
	if item.author != context.viewer and _is_blocked_with(str(item.author), context):
		return false
	return item.visibility == "public" or item.author == context.viewer or item.author in context.friends


## True when the viewer and `other` have blocked each other in either direction.
func _is_blocked_with(other: String, context: Dictionary) -> bool:
	return other != context.viewer and context.has("is_blocked") and context.is_blocked.call(other)


## True when the viewer holds the "content.moderate" permission.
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


## True when the value is text that holds a forbidden control character.
func _has_forbidden_chars(value) -> bool:
	return typeof(value) == TYPE_STRING and _forbidden_chars.search(value) != null


## Keeps screenshots only on the newest MAX_IMAGES_KEPT posts, so stored picture data stays
## bounded. Older posts keep their words; their screenshot documents are queued for removal.
func _drop_oldest_images() -> void:
	var with_image: Array = state.posts.filter(func(post): return post.get("has_image", false))
	var excess := with_image.size() - MAX_IMAGES_KEPT
	for index in range(maxi(excess, 0)):
		_forget_image(with_image[index])


## Marks a post as having no screenshot and queues its screenshot document for removal.
## The removal happens after the next successful feed save (see `_save`).
func _forget_image(item: Dictionary) -> void:
	if item.get("has_image", false) and str(item.id) not in state.image_removals:
		state.image_removals.append(str(item.id))
	item["has_image"] = false


## Removes the screenshot documents queued in `image_removals`. Ids whose document is gone
## leave the queue in memory; the shorter queue is written with the next feed save. Ids
## whose removal failed stay queued and are tried again.
func _remove_pending_images() -> void:
	var waiting: Array = []
	for id in state.image_removals:
		if not storage.delete_document(_image_key(str(id))):
			waiting.append(id)
	state.image_removals = waiting


## Copies each screenshot that an older feed kept inline ("image") into its own document,
## then saves the feed without them. Returns false, leaving the feed on disk untouched,
## when any write fails; true when there was nothing to move or everything was saved.
func _move_inline_images() -> bool:
	var moved := false
	for item in state.posts:
		if not item.has("image"):
			continue
		var data = item.image
		if item.get("has_image", false) and typeof(data) == TYPE_STRING and data != "":
			var key := _image_key(str(item.id))
			# Reading first lets a database-backed store overwrite a document left by an
			# earlier start that failed before the feed was saved.
			var existing: Dictionary = storage.read_document(key, {})
			if not existing.get("ok", false):
				return false
			if str(existing.data.get("data", "")) != data and not storage.write_document(key, {"data": data}):
				return false
		else:
			item["has_image"] = false
		item.erase("image")
		moved = true
	return not moved or storage.write_document("feed", state)


## The viewer's saved sharing choice, or the default (friends only, nothing automatic).
func _preferences_of(viewer: String) -> Dictionary:
	return state.preferences.get(viewer, {"visibility": "friends", "automatic": false})


## A random 32-character hexadecimal id.
func _new_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


## The post with this id, or an empty dictionary.
func _find(id: String) -> Dictionary:
	for item in state.posts:
		if item.id == id:
			return item
	return {}


## The comment with this id on this post, or an empty dictionary. An empty id never matches.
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


## True for a base64 PNG of at most 512 KiB and 2048 x 2048 pixels that Godot can decode.
## The size is read from the PNG header and checked before the image is decoded.
func _valid_png(encoded: String) -> bool:
	if encoded.length() > 700000 or encoded.length() % 4 != 0:
		return false
	# \A and \z match only the true start and end, unlike $, which also matches before a final newline.
	var alphabet := RegEx.new()
	alphabet.compile("\\A[A-Za-z0-9+/]*={0,2}\\z")
	if alphabet.search(encoded) == null:
		return false
	var bytes := Marshalls.base64_to_raw(encoded)
	var png_signature := PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10])
	if bytes.size() < 24 or bytes.size() > 524288 or bytes.slice(0, 8) != png_signature:
		return false
	var width := (int(bytes[16]) << 24) | (int(bytes[17]) << 16) | (int(bytes[18]) << 8) | int(bytes[19])
	var height := (int(bytes[20]) << 24) | (int(bytes[21]) << 16) | (int(bytes[22]) << 8) | int(bytes[23])
	if width < 1 or height < 1 or width > 2048 or height > 2048:
		return false
	var image := Image.new()
	return image.load_png_from_buffer(bytes) == OK


## True when the reports document was read and holds a list of items. A damaged document
## answers 503 and is never overwritten.
func _reports_readable(loaded: Dictionary) -> bool:
	return loaded.get("ok", false) and loaded.data.get("items") is Array


## Writes the feed document, then removes the screenshot documents it no longer points at.
## False when storage refused the feed write; nothing is removed then.
func _save() -> bool:
	if not storage.write_document("feed", state):
		return false
	_remove_pending_images()
	return true


## The document key of a post's screenshot. Post ids are hexadecimal, so the key is a valid
## identifier for the document store.
func _image_key(id: String) -> String:
	return "img_" + id


## A reply in the shape the router expects; "ok" is true for 2xx codes.
func result(code: int, body: Dictionary) -> Dictionary:
	body["ok"] = code >= 200 and code < 300
	return {"code": code, "body": body}
