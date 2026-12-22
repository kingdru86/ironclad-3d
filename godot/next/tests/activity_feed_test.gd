extends SceneTree

## The activity feed's cards: a look per kind, clickable portraits, names and guilds, item artwork,
## shared posts, pinned announcements, SHARE, Only me, per-kind sharing, the staff announcer and
## enlarging a screenshot. Runs against a stand-in for the server connection.

var failures := 0


class FakeTransport:
	extends RefCounted
	signal completed(result: Dictionary)
	var session_token := "token"
	var calls: Array = []

	func request_json(path: String, body: Dictionary = {}, _authorized := true, _method := 2) -> void:
		calls.append([path, body])

	func call_module(path: String, body: Dictionary = {}, _method := 2) -> void:
		calls.append([path, body])


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func cards(view: Node) -> Array:
	return view.find_children("*", "PanelContainer", true, false).filter(func(c): return c.has_meta("kind") and not c.is_queued_for_deletion())


func feed() -> Dictionary:
	return {"ok": true, "path": "/v1/activity/feed?filter=all", "preferences": {"visibility": "friends", "automatic": true, "kinds": {"pvp": false}}, "activities": [
		{"id": "a1", "author": "staffer", "kind": "announcement", "title": "Server maintenance", "body": "Friday", "pinned": true, "official": true, "visibility": "public", "created_at": 1, "comments": [], "reactions": []},
		{"id": "a2", "author": "bob", "kind": "rare_item", "title": "Found Astral Sword", "body": "Bram found a Mythic Astral Sword.", "visibility": "friends", "created_at": 2,
			"item": {"name": "Astral Sword", "rarity": "mythic", "color": "#da7cff", "kind": "sword", "slot": "weapon"}, "comments": [], "reactions": []},
		{"id": "a3", "author": "bob", "kind": "guild", "title": "Founded Iron Wolves", "body": "", "guild": "Iron Wolves", "visibility": "friends", "created_at": 3, "comments": [], "reactions": []},
		{"id": "a4", "author": "ann", "kind": "share", "body": "Look", "visibility": "public", "created_at": 4, "shared": {"id": "a2", "author": "bob", "kind": "rare_item", "title": "Found Astral Sword", "body": "x"}, "comments": [], "reactions": []},
		{"id": "a5", "author": "ann", "kind": "post", "body": "note to self", "visibility": "private", "created_at": 5, "comments": [], "reactions": [], "has_image": true},
	]}


func _initialize() -> void:
	call_deferred("verify")


func verify() -> void:
	var app = load("res://scripts/bootstrap.gd").new()
	root.add_child(app)
	await process_frame
	app.auth.account = {"username": "ann", "user_id": "100-0001", "permissions": []}
	var opened: Array = []
	var context: Dictionary = app.dashboard_context()
	var transport := FakeTransport.new()
	context["transport"] = transport
	context["open_profile"] = func(name): opened.append(name)
	var view: Control = app.module_manager.build_ui("social.activity", context)
	root.add_child(view)
	await process_frame
	transport.completed.emit(feed())
	await process_frame
	var shown := cards(view)
	check(shown.size() == 5, "five cards")
	check(shown[0].find_child("PinnedTag", true, false) != null and shown[0].find_child("KindTag", true, false).text == "OFFICIAL", "the pinned announcement is marked")
	var item_row: Node = shown[1].find_child("ItemFound", true, false)
	check(item_row != null and item_row.find_child("ItemArt", true, false) != null, "a rare find shows the item's artwork")
	check(shown[1].find_child("KindTag", true, false).text == "RARE FIND", "kinds get their own label")
	shown[1].find_child("AuthorLink", true, false).pressed.emit()
	shown[2].find_child("GuildLink", true, false).pressed.emit()
	check(opened == ["bob", "bob"], "names and guild names open profiles: %s" % str(opened))
	check(shown[3].find_child("SharedPost", true, false) != null, "a share shows the original inside it")
	check(shown[3].find_child("ShareButton", true, false) == null and shown[4].find_child("ShareButton", true, false) == null, "shares and Only me posts cannot be shared")
	transport.calls.clear()
	shown[1].find_child("ShareButton", true, false).pressed.emit()
	check(transport.calls[0] == ["/v1/activity/share", {"id": "a2", "body": "", "visibility": "friends"}], "SHARE shares to your feed")
	var privacy: OptionButton = view.find_child("PostPrivacy", true, false)
	check(privacy.item_count == 3 and privacy.get_item_text(2) == "Only me", "posts can be Only me")
	privacy.item_selected.emit(2)
	check(view.model.sharing == "private", "choosing Only me sets it")
	# Per-kind sharing (rebuilt view shows the toggles once sharing is on).
	view.queue_free()
	view = app.module_manager.build_ui("social.activity", context)
	root.add_child(view)
	await process_frame
	check(view.find_child("Share_pvp", true, false) != null and not view.find_child("Share_pvp", true, false).button_pressed and view.find_child("Share_guild", true, false).button_pressed, "per-kind sharing shows the saved choices")
	transport.calls.clear()
	view.find_child("Share_guild", true, false).toggled.emit(false)
	check(transport.calls.back()[0] == "/v1/activity/preferences" and transport.calls.back()[1]["kinds"] == {"guild": false}, "switching a kind saves it")
	check(view.find_child("Announcer", true, false) == null, "players have no announcer")
	# Enlarging a screenshot.
	view.model.images["a5"] = ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	view.model.changed.emit()
	await process_frame
	view.expand_media(view.model.images["a5"])
	await process_frame
	check(root.find_child("MediaPreview", true, false) != null, "a screenshot can be enlarged")
	root.find_child("MediaPreview", true, false).queue_free()
	# Staff get the announcer.
	view.queue_free()
	app.auth.account["permissions"] = ["content.moderate"]
	context = app.dashboard_context()
	context["transport"] = transport
	view = app.module_manager.build_ui("social.activity", context)
	root.add_child(view)
	await process_frame
	check(view.find_child("Announcer", true, false) != null, "staff can post announcements")
	transport.completed.emit({"ok": true, "path": "/v1/activity/feed?filter=all", "activities": "odd"})
	transport.completed.emit({"ok": true, "path": "/v1/activity/feed?filter=all", "activities": [{"id": 5, "kind": "nonsense", "item": "x", "shared": 3}]})
	await process_frame
	check(is_instance_valid(view), "odd feed data breaks nothing")
	app.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
