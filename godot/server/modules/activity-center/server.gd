extends RefCounted
## Activity Center: posts, screenshots, comments and replies, reactions and sharing preferences.
##
## Accounts and identity stay core-owned. One document ("feed") holds the posts and a
## second ("reports") holds reports for moderators. Rules enforced here:
##   - Only the author edits a post. The author deletes it, and so can a moderator
##     ("content.moderate") even for a post that the moderator could not otherwise see.
##   - A comment can be deleted by its author, the post's author or a moderator.
##   - Blocked players neither see nor reply to each other (the context's `is_blocked`).
##   - Spam limits per player come from the context's `rate` function when it is provided.
##   - Post, comment and report-reason text holding a control character or a
##     text-direction override is rejected, not cleaned. Tabs and line breaks (including
##     Windows CRLF) are allowed in posts and comments.
##   - Reading the feed and fetching screenshots are rate limited too, because a
##     screenshot reply can be about 700 KB.
##   - After a saved change it publishes "activity.reacted" and "activity.commented"
##     ({owner, by, post}) for other modules; nothing here depends on who listens.
##   - Game milestones (kinds other than "post") can only come from `record_activity`,
##     which trusted server providers call; no route accepts them. Game modules publish
##     "activity.milestone" {user, kind, title, text} (levels, rebirths, guilds) and this module
##     records it for that player when they share milestones automatically (Home's
##     "Share my game milestones").
##   - Screenshots are PNG files checked for size and content. Only the newest
##     MAX_IMAGES_KEPT screenshots are kept; older posts stay but lose their picture.

const KINDS := ["post", "share", "announcement", "achievement", "pvp", "rare_item", "pet", "guild", "progression", "boss", "territory", "event"]
## Who sees a post: everyone, the author's friends, or only the author.
const VISIBILITIES := ["friends", "public", "private"]
## Kinds a player can switch automatic sharing on or off for, one by one.
const SHARED_KINDS := ["progression", "achievement", "guild", "rare_item", "pvp", "boss", "pet", "territory", "event"]
## Extra details a milestone may carry for its card: the guild, the item found, a PvP opponent and result.
const DETAIL_FIELDS := ["guild", "opponent", "result"]
const MAX_PINNED := 3
const HIGHLIGHT_DAYS := 7
const HIGHLIGHT_LIMIT := 3
const MAX_POST_CHARS := 4000
const MAX_COMMENT_CHARS := 1000
const MAX_COMMENTS_PER_POST := 300
const MAX_POSTS_KEPT := 5000
## Caps the stored picture data at about MAX_IMAGES_KEPT x 700 KB (about 210 MB of
## base64 text). The whole feed, pictures included, is rewritten on every successful POST.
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
	"share": [20, 3600],
	"announce": [10, 3600],
	"feed": [120, 60],
	"image": [120, 60],
}

var directory := ""
var state: Dictionary = {"version": 1, "posts": [], "preferences": {}}
var ready := false
var storage
## Events to publish once the current change has been saved: {topic, payload}.
var _pending_events: Array = []
## Matches C0 control characters except tab (U+0009), line feed (U+000A) and carriage
## return (U+000D); DEL; C1 control characters (U+0080 to U+009F); and the invisible
## text-direction overrides U+202A to U+202E and U+2066 to U+2069.
var _forbidden_chars := RegEx.new()


## Lifecycle start: opens the feed in the core's document store and listens for game milestones.
func module_start(context: Dictionary) -> Variant:
	if not initialize(str(context.get("data_dir", "")), context.get("documents")):
		return "the activity feed could not be read"
	var events = context.get("events")
	if events != null:
		events.subscribe(str(context["id"]), "activity.milestone", _on_milestone)
	return true


## Records a game milestone a module published, for a player who shares them automatically.
## Bad payloads are ignored; record_activity applies the player's sharing choice.
func _on_milestone(_topic: String, payload: Dictionary) -> void:
	var kind := str(payload.get("kind", ""))
	var user := str(payload.get("user", ""))
	if not ready or user.is_empty() or kind in ["post", "announcement"] or _has_forbidden_chars(payload.get("text", "")) or _has_forbidden_chars(payload.get("title", "")):
		return
	record_activity(user, kind, str(payload.get("text", "")), str(payload.get("title", "")), "friends", payload)


## Opens the feed document. False (and every route answers 503) when it cannot be read.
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
	_give_legacy_comments_ids()
	ready = true
	return true


## Routes one request. Every POST runs on a copy of the state, which is restored if saving fails.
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
			"/v1/activity/highlights": return _highlights(viewer, context)
		return result(404, {"error": "Activity route not found."})
	if method != "POST":
		return result(404, {"error": "Activity route not found."})
	var before: Dictionary = state.duplicate(true)
	_pending_events.clear()
	var outcome: Dictionary = _change(path, body, viewer, context)
	if outcome.has("code"):
		return outcome
	if not _save():
		state = before
		return result(503, {"error": "Could not persist activity. Try again."})
	_publish_pending(context)
	return result(200, {"preferences": _preferences_of(viewer)})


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
		"/v1/activity/posts": return _create_post(body, viewer, context)
		"/v1/activity/edit": return _edit_post(body, viewer, context)
		"/v1/activity/delete": return _delete_post(body, viewer, context)
		"/v1/activity/react": return _react(body, viewer, context)
		"/v1/activity/comment": return _comment(body, viewer, context)
		"/v1/activity/comment/delete": return _delete_comment(body, viewer, context)
		"/v1/activity/report": return _report(body, viewer, context)
		"/v1/activity/share": return _share(body, viewer, context)
		"/v1/activity/announce": return _announce(body, viewer, context)
		"/v1/activity/pin": return _pin(body, context)
		"/v1/activity/reports/resolve": return _resolve_report(body, context)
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
		if filter == "games" and item.kind in ["post", "share", "announcement"]:
			continue
		if filter == "posts" and item.kind not in ["post", "share"]:
			continue
		matching.append(item)
	# Pinned announcements first, then newest first.
	matching.sort_custom(func(a, b):
		if bool(a.get("pinned", false)) != bool(b.get("pinned", false)):
			return bool(a.get("pinned", false))
		return float(a.created_at) > float(b.created_at))
	# Only the posts that are returned are copied, not every post the viewer could see.
	var shown: Array = []
	for item in matching.slice(0, FEED_LIMIT):
		shown.append(_public_item(item, context))
	return result(200, {"activities": shown, "preferences": _preferences_of(viewer)})


## The week's most-liked posts the viewer may see (at least one reaction), most liked first.
func _highlights(viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("feed", viewer, context):
		return result(429, {"error": "You are refreshing too fast."})
	var since := Time.get_unix_time_from_system() - HIGHLIGHT_DAYS * 86400
	var picked: Array = state.posts.filter(func(item): return float(item.created_at) >= since and item.reactions.size() > 0 and item.kind != "share" and _can_view(item, context))
	picked.sort_custom(func(a, b): return a.reactions.size() > b.reactions.size() if a.reactions.size() != b.reactions.size() else float(a.created_at) > float(b.created_at))
	var shown: Array = []
	for item in picked.slice(0, HIGHLIGHT_LIMIT):
		shown.append({"id": item.id, "author": item.author, "kind": item.kind, "title": item.get("title", ""), "body": str(item.body).left(140), "likes": item.reactions.size()})
	return result(200, {"highlights": shown})


## A post as a viewer sees it: no image bytes, and no comments from blocked players.
func _public_item(item: Dictionary, context: Dictionary) -> Dictionary:
	var shown: Dictionary = item.duplicate(true)
	shown.erase("image")
	var comments: Array = []
	for comment in shown.comments:
		if not _is_blocked_with(str(comment.author), context):
			comments.append(comment)
	shown["comments"] = comments
	# A share shows the original as it is now: edits come through, and once the original is
	# deleted or hidden from this viewer the share keeps only its own words.
	if shown.get("shared") is Dictionary:
		var original := _find(str(shown.shared.get("id", "")))
		if original.is_empty() or not _can_view(original, context):
			shown["shared"] = {"removed": true}
		else:
			shown["shared"] = {"id": original.id, "author": original.author, "kind": original.kind,
				"title": original.get("title", ""), "body": str(original.get("body", "")).left(MAX_COMMENT_CHARS)}
	return shown


## One screenshot's base64 data, if the viewer may see the post it belongs to.
func _image(route: String, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("image", viewer, context):
		return result(429, {"error": "You are loading screenshots too fast."})
	var item: Dictionary = _find(route.get_slice("id=", 1).get_slice("&", 0))
	if item.is_empty() or not _can_view(item, context) or not item.get("has_image", false):
		return result(404, {"error": "Screenshot unavailable."})
	return result(200, {"image": {"id": item.id, "data": item.image}})


## The open reports. Moderators only.
func _reports(context: Dictionary) -> Dictionary:
	if not _is_moderator(context):
		return result(403, {"error": "You do not have permission to do that."})
	var loaded: Dictionary = storage.read_document("reports", {"version": 1, "items": []})
	if not loaded.get("ok", false):
		return result(503, {"error": "Reports are unavailable. Try again."})
	return result(200, {"reports": loaded.data.items})


# --- writing ----------------------------------------------------------------

## Stores the viewer's sharing choice: who sees automatic milestones and whether they are posted.
## `kinds` ({kind: bool}, optional) switches automatic sharing per kind of milestone; kinds not
## named keep their setting (on by default once automatic sharing is on).
func _set_preferences(body: Dictionary, viewer: String) -> Dictionary:
	var visibility: String = str(body.get("visibility", "friends"))
	if visibility not in VISIBILITIES or not body.get("automatic", false) is bool:
		return result(400, {"error": "Invalid sharing preferences."})
	var kinds: Dictionary = _preferences_of(viewer).get("kinds", {}).duplicate()
	if body.has("kinds"):
		if not body.kinds is Dictionary:
			return result(400, {"error": "Invalid sharing preferences."})
		for kind in body.kinds:
			if str(kind) not in SHARED_KINDS or not body.kinds[kind] is bool:
				return result(400, {"error": "Invalid sharing preferences."})
			kinds[str(kind)] = body.kinds[kind]
	state.preferences[viewer] = {"visibility": visibility, "automatic": body.get("automatic", false), "kinds": kinds}
	return {}


## Adds a player post (kind "post"), optionally with one PNG screenshot.
func _create_post(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("post", viewer, context):
		return result(429, {"error": "You are posting too fast. Try again later."})
	if _has_forbidden_chars(body.get("body", "")):
		return result(400, {"error": "That text contains characters that are not allowed."})
	var text: String = _text(body.get("body", ""))
	var image: String = _text(body.get("image", ""))
	var visibility: String = _text(body.get("visibility", "friends"))
	if text.length() > MAX_POST_CHARS or (text.is_empty() and image.is_empty()) or visibility not in VISIBILITIES:
		return result(400, {"error": "Write a post up to 4,000 characters and choose Public, Friends or Only me."})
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
	_drop_oldest_images()
	return {}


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


## Removes a post with its comments. The author or a moderator may do this; anyone else
## gets the same answer as for a post that does not exist.
func _delete_post(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("delete", viewer, context):
		return result(429, {"error": "Too many deletions. Try again later."})
	var item: Dictionary = _find(_text(body.get("id", "")))
	if item.is_empty() or (item.author != viewer and not _is_moderator(context)):
		return result(404, {"error": "Activity not found."})
	state.posts.erase(item)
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
		if item.author != viewer:
			_pending_events.append({"topic": "activity.reacted", "payload": {"owner": str(item.author), "by": viewer, "post": str(item.id)}})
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
	if item.author != viewer:
		_pending_events.append({"topic": "activity.commented", "payload": {"owner": str(item.author), "by": viewer, "post": str(item.id)}})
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
## Returns false when the kind or visibility is unknown, the player has not turned on
## automatic sharing (announcements ignore that), or saving failed.
func record_activity(author: String, kind: String, text: String, title: String = "", visibility: String = "friends", details: Dictionary = {}) -> bool:
	if kind not in KINDS or kind in ["post", "share"] or visibility not in VISIBILITIES:
		return false
	text = text.left(MAX_POST_CHARS)
	title = title.left(MAX_REASON_CHARS)
	var prefs: Dictionary = state.preferences.get(author, {"automatic": false})
	if kind != "announcement" and (not bool(prefs.get("automatic", false)) or not bool(prefs.get("kinds", {}).get(kind, true))):
		return false
	if kind != "announcement":
		visibility = str(prefs.get("visibility", "friends"))
	var before: Dictionary = state.duplicate(true)
	var post := {
		"id": _new_id(), "author": author, "kind": kind, "body": text, "title": title,
		"visibility": visibility, "created_at": Time.get_unix_time_from_system(),
		"comments": [], "reactions": [], "has_image": false,
	}
	post.merge(_clean_details(details))
	state.posts.append(post)
	if not _save():
		state = before
		return false
	return true


## Shares a post the viewer may see to their own feed: a "share" post holding a copy of the
## original's author, kind, title and words (not its picture), with an optional comment. Private
## posts and shares of shares cannot be shared.
func _share(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _allow("share", viewer, context):
		return result(429, {"error": "You are sharing too fast. Try again later."})
	var original := _find(_text(body.get("id", "")))
	if original.is_empty() or not _can_view(original, context):
		return result(404, {"error": "Post not found."})
	if original.visibility == "private" or original.kind == "share":
		return result(400, {"error": "That post cannot be shared."})
	var visibility: String = _text(body.get("visibility", "friends"))
	if _has_forbidden_chars(body.get("body", "")) or _text(body.get("body", "")).length() > MAX_COMMENT_CHARS or visibility not in VISIBILITIES:
		return result(400, {"error": "Add up to 1,000 characters and choose who sees the share."})
	state.posts.append({
		"id": _new_id(), "author": viewer, "kind": "share", "body": _text(body.get("body", "")), "title": "",
		"visibility": visibility, "created_at": Time.get_unix_time_from_system(), "comments": [], "reactions": [], "has_image": false,
		"shared": {"id": original.id, "author": original.author, "kind": original.kind, "title": original.get("title", ""),
			"body": str(original.get("body", "")).left(MAX_COMMENT_CHARS)},
	})
	_pending_events.append({"topic": "activity.shared", "payload": {"owner": original.author, "by": viewer, "post": original.id}})
	return {}


## An official announcement from staff ("content.moderate"), public, optionally pinned to the top.
func _announce(body: Dictionary, viewer: String, context: Dictionary) -> Dictionary:
	if not _is_moderator(context):
		return result(403, {"error": "Only staff can post announcements."})
	if not _allow("announce", viewer, context):
		return result(429, {"error": "Too many announcements. Try again later."})
	var title: String = _text(body.get("title", ""))
	var text: String = _text(body.get("body", ""))
	if title.is_empty() or title.length() > MAX_REASON_CHARS or text.length() > MAX_POST_CHARS or _has_forbidden_chars(title) or _has_forbidden_chars(text) or not body.get("pinned", false) is bool:
		return result(400, {"error": "Give the announcement a title (up to 200 characters) and up to 4,000 characters of text."})
	if body.get("pinned", false) and _pinned_count() >= MAX_PINNED:
		return result(409, {"error": "At most %d announcements can be pinned. Unpin one first." % MAX_PINNED})
	state.posts.append({
		"id": _new_id(), "author": viewer, "kind": "announcement", "body": text, "title": title, "official": true,
		"pinned": body.get("pinned", false), "visibility": "public", "created_at": Time.get_unix_time_from_system(),
		"comments": [], "reactions": [], "has_image": false,
	})
	return {}


## Staff pin or unpin an announcement.
func _pin(body: Dictionary, context: Dictionary) -> Dictionary:
	if not _is_moderator(context):
		return result(403, {"error": "Only staff can pin announcements."})
	var item := _find(_text(body.get("id", "")))
	if item.is_empty() or item.kind != "announcement" or not body.get("pinned") is bool:
		return result(400, {"error": "Choose an announcement and pinned true or false."})
	if body.pinned and not item.get("pinned", false) and _pinned_count() >= MAX_PINNED:
		return result(409, {"error": "At most %d announcements can be pinned. Unpin one first." % MAX_PINNED})
	item["pinned"] = body.pinned
	return {}


func _pinned_count() -> int:
	return state.posts.filter(func(post): return post.get("pinned", false)).size()


## The card details a milestone may carry, kept only when they are clean text (or, for "item",
## a clean {name, rarity, color, kind}).
func _clean_details(details: Dictionary) -> Dictionary:
	var kept := {}
	for field in DETAIL_FIELDS:
		var value = details.get(field)
		if value is String and not value.strip_edges().is_empty() and value.length() <= 64 and not _has_forbidden_chars(value):
			kept[field] = value.strip_edges()
	var item = details.get("item")
	if item is Dictionary:
		var clean := {}
		for field in ["name", "rarity", "color", "kind", "slot"]:
			var value = item.get(field)
			if value is String and value.length() <= 64 and not _has_forbidden_chars(value):
				clean[field] = value
		if clean.has("name"):
			kept["item"] = clean
	return kept


# --- helpers ----------------------------------------------------------------

## True when the viewer may see this post: not blocked, and public, their own, or from a friend.
func _can_view(item: Dictionary, context: Dictionary) -> bool:
	if item.author != context.viewer and _is_blocked_with(str(item.author), context):
		return false
	if item.visibility == "private":
		return item.author == context.viewer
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


## Keeps screenshots only on the newest MAX_IMAGES_KEPT posts, so the feed document that is
## written on every change stays bounded. Older posts keep their words.
func _drop_oldest_images() -> void:
	var with_image: Array = state.posts.filter(func(post): return post.get("has_image", false) and post.get("image", "") != "")
	var excess := with_image.size() - MAX_IMAGES_KEPT
	for index in range(maxi(excess, 0)):
		with_image[index]["image"] = ""
		with_image[index]["has_image"] = false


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


## Writes the feed document. False when storage refused the write.
func _save() -> bool:
	return storage.write_document("feed", state)


## A reply in the shape the router expects; "ok" is true for 2xx codes.
func result(code: int, body: Dictionary) -> Dictionary:
	body["ok"] = code >= 200 and code < 300
	return {"code": code, "body": body}
