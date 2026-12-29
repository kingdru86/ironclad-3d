extends SceneTree

## The community header: the zodiac strip, unread-count badges, the account menu (profile,
## privacy, status, settings, sign out), the SEARCH page and the theme and header pickers.

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func _initialize() -> void:
	call_deferred("verify")


func verify() -> void:
	var app = load("res://scripts/bootstrap.gd").new()
	root.add_child(app)
	await process_frame
	app.auth.account = {"username": "ann", "user_id": "100-0001"}
	app.social.friends = ["bob"]
	app.social.receive_friend_request("eve")
	app.social.receive_friend_request("dan")
	app.show_home()
	await process_frame
	var shell: Node = app.ui.find_child("CommunityShell", false, false)
	var strip: TextureRect = shell.find_child("HeaderStrip", true, false)
	check(strip != null and strip.texture.get_width() == 1600 and strip.texture.get_height() == 300 and strip.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "the zodiac panorama (1600 x 300) is pinned at the top, whole")
	check(shell.find_child("HeaderBanner", true, false) == null, "with a strip, Home shows no second banner")
	await process_frame
	await process_frame
	var cap: float = strip.get_viewport_rect().size.y * shell.STRIP_MAX_SHARE
	check(absf(strip.size.y - minf(strip.size.x * 300.0 / 1600.0, cap)) <= 1.5, "the strip keeps its shape, capped on short screens (%.0f x %.0f)" % [strip.size.x, strip.size.y])
	check(strip.size.y <= cap + 1.0, "and never takes more than about a fifth of the screen height")
	# A header with no strip falls back to the whole banner on Home.
	var strips_of: Callable = func(): return app.appearance.strip_path()
	app.appearance.select_header("theme")
	app.appearance.select_theme("dark")
	app.show_home()
	await process_frame
	shell = app.ui.find_child("CommunityShell", false, false)
	check(strips_of.call() != "" or shell.find_child("HeaderBanner", true, false) != null, "without a strip, Home shows the whole banner")
	shell._show_counts()
	var friends_badge: Label = shell._badges.get("FRIENDS")
	check(friends_badge != null and friends_badge.visible and friends_badge.text == "2", "friend requests are counted on Friends")
	check(not shell._badges["MESSAGES"].visible, "no badge at zero")
	var menu: MenuButton = shell.find_child("AccountMenu", true, false)
	var actions: Array = menu.get_meta("actions")
	check(menu.text.begins_with("ann") and actions.has("View profile") and actions.has("Privacy") and actions.has("Settings") and actions.has("Sign out"), "the account menu: %s" % str(actions))
	check(actions.filter(func(a): return "Status:" in a).size() == 4 and actions.any(func(a): return a.begins_with("● Status: Online")), "your status can be changed from the account menu")
	var busy: int = actions.find(actions.filter(func(a): return a.ends_with("Busy"))[0])
	menu.get_popup().id_pressed.emit(busy)
	check(app.module_manager.provider_of("presence").state == "busy", "choosing Busy sets it")
	app.module_manager.provider_of("presence").set_state("online")
	# Search.
	shell.go("SEARCH")
	await process_frame
	var page: Node = app.ui.find_child("SearchPage", true, false)
	check(page != null, "⌕ opens the search page")
	page.handle_reply({"ok": true, "path": "/v1/search/find?q=iron", "results": [
		{"kind": "player", "id": "bob", "title": "bob", "subtitle": "ID 100-0002"},
		{"kind": "guild", "id": "g1", "title": "Iron Wolves", "subtitle": "2 members • Eternal"},
		{"kind": "event", "id": "e1", "title": "Iron Arena Night", "subtitle": "2026-12-24 20:00 UTC"}, "junk"]})
	var rows: Array = page.find_children("Result_*", "Button", true, false)
	check(rows.size() == 3, "results are listed by kind")
	page.find_child("Result_player", true, false).pressed.emit()
	await process_frame
	check(app.social_screens.viewing_player == "bob", "a player opens their profile")
	# Theme and header pickers in Settings.
	app.social_screens.show_settings()
	await process_frame
	var headers: OptionButton = app.ui.find_child("HeaderPicker", true, false)
	var themes: OptionButton = app.ui.find_child("ThemePicker", true, false)
	check(themes != null and themes.item_count >= 3 and headers != null and headers.item_count == 13, "theme and header pickers (match + 12 zodiac)")
	var before: String = app.appearance.header_path()
	headers.item_selected.emit(5)
	check(app.appearance.selected_header != "theme" and app.appearance.header_path() != "", "choosing a header keeps it")
	app.appearance.select_header("theme")
	check(before != "", "a header is always available")
	# The friend list reloads every few seconds: it must not redraw the page being read.
	app.show_settings()
	await process_frame
	var open_page: Node = app.ui.get_child(0)
	var reply := {"ok": true, "path": "/v1/friends", "friends": [], "requests": [], "outgoing": [], "blocked": []}
	app._remote_auth_completed(reply.duplicate(true))
	app._remote_auth_completed(reply.duplicate(true))
	await process_frame
	check(app.ui.get_child(0) == open_page, "an unchanged friend list leaves the page alone")
	reply["friends"] = [{"username": "newpal", "online": true}]
	app._remote_auth_completed(reply.duplicate(true))
	await process_frame
	var rail: Node = app.ui.find_child("FriendsColumn", true, false)
	var names: Array = rail.find_children("*", "", true, false).map(func(n): return str(n.get("text")) + str(n.get("tooltip_text")) + n.name) if rail != null else []
	check(app.ui.get_child(0) == open_page and names.any(func(t): return "newpal" in t.to_lower()), "a new friend updates only the friends rail")
	app.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
