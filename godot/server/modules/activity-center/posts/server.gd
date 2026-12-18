extends RefCounted
## Activity part "posts": players write, edit and delete their own posts, with an optional
## PNG screenshot. Routes (paths unchanged from before the split):
##   POST /v1/activity/posts    a new post (kind "post"); game milestones are refused here
##   POST /v1/activity/edit     the author changes the words or who can see a post
##   POST /v1/activity/delete   the author, or a moderator, removes a post with its comments
##   GET  /v1/activity/image    one screenshot's data, if the viewer may see its post
## Screenshots are PNG files checked for size and content. Only the newest MAX_IMAGES_KEPT
## screenshots are kept; older posts stay but lose their picture.
## The posts live in the parent's feed document. Without this part those routes answer 404;
## the posts already saved still show in the feed.

const ID := "activity-posts"
const MAX_POST_CHARS := 4000
const MAX_POSTS_KEPT := 5000
## Caps the stored picture data at about MAX_IMAGES_KEPT x 700 KB.
const MAX_IMAGES_KEPT := 300
const VISIBILITIES := ["friends", "public"]
## Action -> [allowed count, window in seconds], per player.
const LIMITS := {
	"post": [10, 3600],
	"edit": [30, 3600],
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
		"POST /v1/activity/posts": create_post,
		"POST /v1/activity/edit": edit_post,
		"POST /v1/activity/delete": delete_post,
		"GET /v1/activity/image": image,
	}


## Adds a player post (kind "post"), optionally with one PNG screenshot.
func create_post(body: Dictionary, viewer: String, context: Dictionary, feed) -> Dictionary:
	if not feed.allow("post", LIMITS["post"], viewer, context):
		return feed.result(429, {"error": "You are posting too fast. Try again later."})
	if feed.has_forbidden_chars(body.get("body", "")):
		return feed.result(400, {"error": "That text contains characters that are not allowed."})
	var words: String = feed.text(body.get("body", ""))
	var picture: String = feed.text(body.get("image", ""))
	var visibility: String = feed.text(body.get("visibility", "friends"))
	if words.length() > MAX_POST_CHARS or (words.is_empty() and picture.is_empty()) or visibility not in VISIBILITIES:
		return feed.result(400, {"error": "Write a post up to 4,000 characters and choose Friends or Public."})
	if body.has("kind") and str(body.kind) != "post":
		return feed.result(403, {"error": "Game accomplishments must come from a trusted server module."})
	if not picture.is_empty() and not valid_png(picture):
		return feed.result(400, {"error": "Use a PNG screenshot up to 512 KiB and 2048×2048 pixels."})
	feed.state.posts.append({
		"id": feed.new_id(), "author": viewer, "kind": "post", "body": words, "title": "",
		"visibility": visibility, "created_at": Time.get_unix_time_from_system(),
		"comments": [], "reactions": [], "has_image": not picture.is_empty(), "image": picture,
	})
	while feed.state.posts.size() > MAX_POSTS_KEPT:
		feed.state.posts.pop_front()
	_drop_oldest_images(feed)
	return {}


## The author changes the words or who can see a post. Screenshots and game milestones stay as they are.
func edit_post(body: Dictionary, viewer: String, context: Dictionary, feed) -> Dictionary:
	if not feed.allow("edit", LIMITS["edit"], viewer, context):
		return feed.result(429, {"error": "You are editing too fast. Try again later."})
	var item: Dictionary = feed.find(feed.text(body.get("id", "")))
	if item.is_empty() or item.author != viewer or item.kind != "post":
		return feed.result(404, {"error": "Activity not found."})
	if feed.has_forbidden_chars(body.get("body", "")):
		return feed.result(400, {"error": "That text contains characters that are not allowed."})
	var words: String = feed.text(body.get("body", item.body))
	var visibility: String = feed.text(body.get("visibility", item.visibility))
	if words.length() > MAX_POST_CHARS or (words.is_empty() and not item.get("has_image", false)) or visibility not in VISIBILITIES:
		return feed.result(400, {"error": "Write a post up to 4,000 characters and choose Friends or Public."})
	item["body"] = words
	item["visibility"] = visibility
	item["edited_at"] = Time.get_unix_time_from_system()
	return {}


## Removes a post with its comments. The author or a moderator may do this; anyone else
## gets the same answer as for a post that does not exist.
func delete_post(body: Dictionary, viewer: String, context: Dictionary, feed) -> Dictionary:
	if not feed.allow("delete", LIMITS["delete"], viewer, context):
		return feed.result(429, {"error": "Too many deletions. Try again later."})
	var item: Dictionary = feed.find(feed.text(body.get("id", "")))
	if item.is_empty() or (item.author != viewer and not feed.is_moderator(context)):
		return feed.result(404, {"error": "Activity not found."})
	feed.state.posts.erase(item)
	return {}


## One screenshot's base64 data, if the viewer may see the post it belongs to.
func image(route: String, _viewer: String, context: Dictionary, feed) -> Dictionary:
	var item: Dictionary = feed.find(route.get_slice("id=", 1).get_slice("&", 0))
	if item.is_empty() or not feed.can_view(item, context) or not item.get("has_image", false):
		return feed.result(404, {"error": "Screenshot unavailable."})
	return feed.result(200, {"image": {"id": item.id, "data": item.image}})


## True for a base64 PNG of at most 512 KiB and 2048 x 2048 pixels that Godot can decode.
## The size is read from the PNG header and checked before the image is decoded.
static func valid_png(encoded: String) -> bool:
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
	var picture := Image.new()
	return picture.load_png_from_buffer(bytes) == OK


## Keeps screenshots only on the newest MAX_IMAGES_KEPT posts, so stored picture data
## (and the copy made before each change) stays bounded. Older posts keep their words.
func _drop_oldest_images(feed) -> void:
	var with_image: Array = feed.state.posts.filter(func(post): return post.get("has_image", false) and post.get("image", "") != "")
	var excess := with_image.size() - MAX_IMAGES_KEPT
	for index in range(maxi(excess, 0)):
		with_image[index]["image"] = ""
		with_image[index]["has_image"] = false
