extends RefCounted
## Activity part "comments and reactions". Routes (paths unchanged from before the split):
##   POST /v1/activity/comment          a comment, or a reply when `parent` names a comment
##   POST /v1/activity/comment/delete   blanks a comment (its author, the post's author or a moderator)
##   POST /v1/activity/react            adds the viewer's reaction, or removes it when already there
## After a saved change the parent publishes "activity.commented" and "activity.reacted"
## ({owner, by, post}) for other modules, such as notifications.
## Comments live on their post in the parent's feed document. Without this part those routes
## answer 404; comments and reactions already saved still show.

const ID := "activity-comments"
const MAX_COMMENT_CHARS := 1000
const MAX_COMMENTS_PER_POST := 300
## Action -> [allowed count, window in seconds], per player. "delete" is shared with the posts
## part, as before the split: deleting posts and comments counts against one limit.
const LIMITS := {
	"comment": [30, 3600],
	"react": [120, 3600],
	"delete": [60, 3600],
}

var _feed


## Joins the activity feed. Does nothing when the activity center is off.
func module_start(context: Dictionary) -> Variant:
	_feed = context["services"].get_service("activity.feed")
	if _feed != null:
		_feed.register_part(ID, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _feed != null:
		_feed.unregister_part(ID)
	_feed = null


## The routes this part serves.
func activity_routes() -> Dictionary:
	return {
		"POST /v1/activity/comment": comment,
		"POST /v1/activity/comment/delete": delete_comment,
		"POST /v1/activity/react": react,
	}


## Adds the viewer's reaction to a post, or removes it when it is already there.
func react(body: Dictionary, viewer: String, context: Dictionary, feed) -> Dictionary:
	if not feed.allow("react", LIMITS["react"], viewer, context):
		return feed.result(429, {"error": "Too many reactions. Try again later."})
	var item: Dictionary = feed.find(feed.text(body.get("id", "")))
	if item.is_empty() or not feed.can_view(item, context):
		return feed.result(404, {"error": "Activity not found."})
	if viewer in item.reactions:
		item.reactions.erase(viewer)
	else:
		item.reactions.append(viewer)
		if item.author != viewer:
			feed.publish("activity.reacted", {"owner": str(item.author), "by": viewer, "post": str(item.id)})
	return {}


## A comment, or a reply when `parent` names a comment. Replies stay one level deep:
## replying to a reply attaches to the top comment.
func comment(body: Dictionary, viewer: String, context: Dictionary, feed) -> Dictionary:
	if not feed.allow("comment", LIMITS["comment"], viewer, context):
		return feed.result(429, {"error": "You are commenting too fast. Try again later."})
	var item: Dictionary = feed.find(feed.text(body.get("id", "")))
	if item.is_empty() or not feed.can_view(item, context):
		return feed.result(404, {"error": "Activity not found."})
	if feed.has_forbidden_chars(body.get("body", "")):
		return feed.result(400, {"error": "That text contains characters that are not allowed."})
	var words: String = feed.text(body.get("body", ""))
	if words.is_empty() or words.length() > MAX_COMMENT_CHARS:
		return feed.result(400, {"error": "Comment must contain 1–1,000 characters."})
	if item.comments.size() >= MAX_COMMENTS_PER_POST:
		return feed.result(409, {"error": "This post has too many comments."})
	var parent_id := ""
	if body.has("parent"):
		var parent: Dictionary = feed.find_comment(item, feed.text(body.parent))
		if parent.is_empty() or parent.get("deleted", false) or feed.is_blocked_with(str(parent.author), context):
			return feed.result(404, {"error": "Comment not found."})
		parent_id = str(parent.get("parent", "")) if str(parent.get("parent", "")) != "" else str(parent.id)
	item.comments.append({
		"id": feed.new_id(), "author": viewer, "body": words, "parent": parent_id,
		"deleted": false, "created_at": Time.get_unix_time_from_system(),
	})
	if item.author != viewer:
		feed.publish("activity.commented", {"owner": str(item.author), "by": viewer, "post": str(item.id)})
	return {}


## Blanks one comment but keeps its slot, so replies underneath still make sense.
## Allowed for the comment's author, the post's author and moderators.
func delete_comment(body: Dictionary, viewer: String, context: Dictionary, feed) -> Dictionary:
	if not feed.allow("delete", LIMITS["delete"], viewer, context):
		return feed.result(429, {"error": "Too many deletions. Try again later."})
	var item: Dictionary = feed.find(feed.text(body.get("id", "")))
	if item.is_empty() or (not feed.can_view(item, context) and not feed.is_moderator(context)):
		return feed.result(404, {"error": "Activity not found."})
	var target: Dictionary = feed.find_comment(item, feed.text(body.get("comment_id", "")))
	if target.is_empty() or target.get("deleted", false):
		return feed.result(404, {"error": "Comment not found."})
	var allowed: bool = viewer in [target.author, item.author] or feed.is_moderator(context)
	if not allowed:
		return feed.result(404, {"error": "Comment not found."})
	target["body"] = ""
	target["deleted"] = true
	return {}
