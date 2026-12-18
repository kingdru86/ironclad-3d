extends SceneTree
## The activity family: the parent works alone, each part works with only the parent, a part
## without its parent does nothing, routes of a part that is off answer 404, filters of a part
## that is off are ignored, and the module host starts the parts after the parent and stops
## them with it. Data written by the parts lives in the parent's feed document.
## Run: AUTH_TEST_DIR=<empty dir> godot --headless --path godot/server --script tests/activity_family_test.gd

const Services = preload("res://modkit/services.gd")
const Feed = preload("res://modules/activity-center/server.gd")
const PARTS := {
	"activity-posts": "res://modules/activity-center/posts/server.gd",
	"activity-comments": "res://modules/activity-center/comments/server.gd",
	"activity-filters": "res://modules/activity-center/filters/server.gd",
}

var failures := 0
var alice := {"viewer": "alice", "friends": ["bob"]}
var bob := {"viewer": "bob", "friends": ["alice"]}


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	var directory := OS.get_environment("AUTH_TEST_DIR")
	if directory.is_empty():
		printerr("AUTH_TEST_DIR required")
		quit(1)
		return

	# A part whose parent is missing does nothing and does not fail.
	for id in PARTS:
		var orphan = load(PARTS[id]).new()
		check(orphan.module_start({"services": Services.new()}) == true, "%s without its parent starts quietly" % id)
		orphan.module_stop({})

	# The parent alone: the feed, preferences and milestones work; part routes are 404.
	var services := Services.new()
	var feed = Feed.new()
	check(feed.initialize(directory.path_join("alone")), "the parent opens its feed")
	check(feed.handle("POST", "/v1/activity/posts", {"body": "hi"}, alice).code == 404, "no posts part: posting is 404")
	check(feed.handle("POST", "/v1/activity/react", {"id": "x"}, alice).code == 404, "no comments part: reacting is 404")
	check(feed.handle("GET", "/v1/activity/image?id=x", {}, alice).code == 404, "no posts part: screenshots are 404")
	check(feed.handle("POST", "/v1/activity/preferences", {"visibility": "friends", "automatic": true}, alice).code == 200, "preferences work alone")
	check(feed.record_activity("alice", "pvp", "Won", "Arena"), "milestones work alone")
	check(feed.record_activity("alice", "announcement", "Hello", "News", "public"), "announcements work alone")
	var all_items: Array = feed.handle("GET", "/v1/activity/feed?filter=all", {}, bob).body.activities
	check(all_items.size() == 2, "a friend sees both")
	check(feed.handle("GET", "/v1/activity/feed?filter=games", {}, bob).body.activities.size() == 2, "no filters part: a filter is ignored")
	check(feed.handle("GET", "/v1/activity/feed?filter=nonsense", {}, bob).code == 200, "no filters part: any filter name is ignored")

	# Each part with only the parent.
	var posts = load(PARTS["activity-posts"]).new()
	feed.register_part("activity-posts", posts)
	check(feed.handle("POST", "/v1/activity/posts", {"body": "first", "visibility": "friends"}, alice).code == 200, "posts part: posting works")
	var post_id := str(feed.state.posts.back().id)
	check(feed.handle("POST", "/v1/activity/comment", {"id": post_id, "body": "x"}, bob).code == 404, "posts alone: commenting is still 404")
	feed.unregister_part("activity-posts")
	check(feed.handle("POST", "/v1/activity/edit", {"id": post_id, "body": "changed"}, alice).code == 404, "posts switched off: editing is 404")
	check(feed.find(post_id).body == "first", "the post stays when the posts part is off")

	var comments = load(PARTS["activity-comments"]).new()
	feed.register_part("activity-comments", comments)
	check(feed.handle("POST", "/v1/activity/comment", {"id": post_id, "body": "nice"}, bob).code == 200, "comments part: commenting works")
	check(feed.handle("POST", "/v1/activity/react", {"id": post_id}, bob).code == 200, "comments part: reacting works")
	check(feed.find(post_id).comments.size() == 1 and feed.find(post_id).reactions == ["bob"], "they are saved on the post")
	feed.unregister_part("activity-comments")

	var filters = load(PARTS["activity-filters"]).new()
	feed.register_part("activity-filters", filters)
	check(feed.handle("GET", "/v1/activity/feed?filter=posts", {}, bob).body.activities.size() == 1, "filters part: posts filter")
	check(feed.handle("GET", "/v1/activity/feed?filter=games", {}, bob).body.activities.size() == 1, "filters part: games filter")
	check(feed.handle("GET", "/v1/activity/feed?filter=nonsense", {}, bob).code == 400, "filters part: an unknown filter is refused")
	feed.unregister_part("activity-filters")

	# A failed change leaves nothing behind and publishes nothing.
	feed.register_part("activity-comments", comments)
	var before: int = feed.find(post_id).comments.size()
	check(feed.handle("POST", "/v1/activity/comment", {"id": post_id, "body": ""}, bob).code == 400, "an empty comment is refused")
	check(feed.find(post_id).comments.size() == before, "and nothing was added")
	feed.unregister_part("activity-comments")

	# Through the module host: the parent offers the service, parts register, stop order holds.
	_check_host(directory.path_join("host"))
	print("Activity family: %d failures" % failures)
	quit(0 if failures == 0 else 1)


func _check_host(directory: String) -> void:
	DirAccess.make_dir_recursive_absolute(directory)
	var catalog := directory.path_join("catalog.json")
	var paths: Array = ["res://modules/activity-center/manifest.json"]
	for id in PARTS:
		paths.append(PARTS[id].get_base_dir().path_join("manifest.json"))
	var file := FileAccess.open(catalog, FileAccess.WRITE)
	file.store_string(JSON.stringify(paths))
	file.close()
	OS.set_environment("HTTP_MODULE_CATALOG", catalog)
	var service = load("res://module_service.gd").new()
	service.start(directory)
	var running: bool = service.host.is_enabled("activity-center")
	for id in PARTS:
		running = running and service.host.is_enabled(id)
	check(running, "the parent and all three parts start: %s" % str(service.admin_report()))
	var feed = service.host.services.get_service("activity.feed")
	check(feed != null and feed.parts.size() == 3, "every part registered with the parent")
	var reply: Dictionary = service.handle("activity-center", "POST", "/v1/activity/posts", {"body": "via host", "visibility": "public"}, alice.duplicate())
	check(reply.code == 200, "a post goes through the host: %s" % str(reply))
	check(not service.set_enabled("activity-center", false) or not service.host.is_enabled("activity-posts"), "the parent does not stop while leaving parts running")
	for id in PARTS:
		service.set_enabled(id, false)
	check(feed.parts.is_empty(), "each part leaves the parent when stopped")
	service.set_enabled("activity-center", false)
	check(service.host.services.get_service("activity.feed") == null, "the service goes with the parent")
	OS.set_environment("HTTP_MODULE_CATALOG", "")
