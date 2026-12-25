extends SceneTree

## The community Home's right rail and status picker: find a player, friend requests, friends
## sorted by presence with a ⋯ menu (profile, message, party actions from the party module),
## the modules' panels in order (party, events, server, featured, highlights) filled from server
## replies, the presence picker, and the party list in the HUD. No server: replies are emitted.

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
	var party = app.module_manager.modules["party"]["provider"]
	app.social.friends = ["bob", "cat", "dan"]
	app.social.presence = {"bob": {"state": "busy", "game": ""}, "cat": {"state": "in_game", "game": "Cara (Seasonal)"}, "dan": {"state": "offline", "game": ""}}
	app.social.receive_friend_request("eve")
	app.show_home()
	await process_frame
	var shell: Node = app.ui.find_child("CommunityShell", false, false)
	var rail: Node = shell.find_child("FriendsColumn", true, false)
	check(rail != null, "the right rail is drawn")
	var rows: Array = rail.get_node("People").find_children("Friend_*", "HBoxContainer", false, false).map(func(r): return str(r.name))
	check(rows == ["Friend_cat", "Friend_bob", "Friend_dan"], "in game, then busy, then offline: %s" % str(rows))
	var cat_text: String = rail.get_node("People").find_child("Friend_cat", false, false).find_children("*", "Label", true, false)[0].text
	check(cat_text == "● In game • Cara (Seasonal)", "what a friend plays shows: %s" % cat_text)
	# Panels: order and contents.
	var panels: Array = []
	for name: String in ["PartyPanel", "UpcomingEvents", "ServerStatus", "FeaturedAchievements", "Highlights"]:
		var found: Node = rail.find_child(name, true, false)
		check(found != null, "%s panel is on Home" % name)
		panels.append(found.get_index() if found != null else -1)
	check(panels == panels.duplicate().filter(func(i): return i >= 0) and panels == (func(): var sorted := panels.duplicate(); sorted.sort(); return sorted).call(), "panels in order: %s" % str(panels))
	var transport = app.remote_auth
	transport.completed.emit({"ok": true, "path": "/v1/status/summary", "status": "online", "population": {"total": 12, "worlds": {"Eternal": 8, "Seasonal": 4}, "max": 200},
		"maintenance": {"message": "Patch tonight", "starts_at": int(Time.get_unix_time_from_system()) + 3600}})
	transport.completed.emit({"ok": true, "path": "/v1/events/list", "events": [{"id": "e1", "title": "Arena night", "starts_at": int(Time.get_unix_time_from_system()) + 7200, "going": 5}]})
	transport.completed.emit({"ok": true, "path": "/v1/identity/featured", "featured": [{"username": "bob", "id": "mythic_find", "name": "Mythic Find", "title": "the Fortunate", "earned": 1}]})
	transport.completed.emit({"ok": true, "path": "/v1/activity/highlights", "highlights": [{"id": "a1", "author": "cat", "kind": "post", "title": "", "body": "Raid tonight", "likes": 4}]})
	transport.completed.emit({"ok": false, "path": "/v1/events/list", "error": "Too fast."})
	await process_frame
	check(rail.find_child("ServerPopulation", true, false).text == "12 playing  (Eternal 8 · Seasonal 4)", "server population per game version")
	check(rail.find_child("MaintenanceNotice", true, false).text.begins_with("⚠ Patch tonight"), "the maintenance notice")
	check(rail.find_child("UpcomingEvents", true, false).find_children("*", "Label", true, false).any(func(l): return l.text == "Too fast."), "a failed panel shows the server's message")
	var featured: Button = rail.find_child("Featured_bob", true, false)
	check(featured != null and featured.text == "★ bob — Mythic Find  (the Fortunate)", "friends' new badges are featured")
	check(rail.find_child("Highlight", true, false).text == "♥ 4  cat: Raid tonight", "the week's highlights")
	# Requests.
	check(rail.find_child("RequestsTitle", true, false).text == "REQUESTS  1", "incoming requests are counted")
	rail.find_child("Request_eve", true, false).find_child("Accept", false, false).pressed.emit()
	await process_frame
	check("eve" in app.social.friends, "accepting a request adds the friend")
	# Party state, then the friend menu offers party actions.
	transport.completed.emit({"ok": true, "path": "/v1/party/state", "party": {"id": "p1", "leader": "ann", "open": true, "max": 4,
		"members": [{"username": "ann", "leader": true, "in_game": true, "character": "Aria", "class": "Archer", "world": "Eternal"}, {"username": "bob", "leader": false, "in_game": false}]},
		"invites": [{"party": "p9", "from": "cat", "leader": "cat", "size": 2}], "joinable": ["cat"]})
	app.show_home()
	await process_frame
	shell = app.ui.find_child("CommunityShell", false, false)
	rail = shell.find_child("FriendsColumn", true, false)
	var cat_menu: MenuButton = rail.get_node("People").find_child("Friend_cat", false, false).find_child("FriendMenu", false, false)
	check(cat_menu.get_meta("actions") == ["View profile", "Message", "Invite to party", "Join party"], "a friend's menu: %s" % str(cat_menu.get_meta("actions")))
	var bob_menu: MenuButton = rail.get_node("People").find_child("Friend_bob", false, false).find_child("FriendMenu", false, false)
	check(bob_menu.get_meta("actions") == ["View profile", "Message"], "no invite for someone already in your party")
	var panel: Node = rail.find_child("PartyPanel", true, false)
	check(panel.find_child("Member_ann", true, false) != null and panel.find_child("Member_bob", true, false) != null and panel.find_child("PartyOpen", true, false) != null, "the party panel lists members and the leader's options")
	check(panel.find_child("PartyInvite", true, false) != null, "invites can be answered")
	# Presence picker.
	var picker: OptionButton = shell.find_child("PresencePicker", true, false)
	check(picker != null and picker.item_count == 4, "the status picker offers Online, Away, Busy and Invisible")
	if picker != null:
		picker.item_selected.emit(2)
		check(app.module_manager.modules["presence"]["provider"].state == "busy", "choosing Busy sets it")
		picker.item_selected.emit(0)
	# Without the party module: no party panel, no party actions.
	app.module_manager.disable("party")
	app.show_home()
	await process_frame
	rail = app.ui.find_child("CommunityShell", false, false).find_child("FriendsColumn", true, false)
	check(rail.find_child("PartyPanel", true, false) == null and rail.get_node("People").find_child("Friend_cat", false, false).find_child("FriendMenu", false, false).get_meta("actions") == ["View profile", "Message"], "party off: no panel and no party actions")
	app.module_manager.enable("party")
	party.module_disable(null)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://presence.cfg"))
	app.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
