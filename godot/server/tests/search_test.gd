extends SceneTree

# Community search: exact players only (never browsing names), guilds, groups and events found by
# their own modules through "search.query", visibility and blocks respected, and rows cleaned
# and capped. Run: godot --headless --path godot/server --script tests/search_test.gd

const IdentityTest := preload("res://tests/identity_test.gd")
const ItemsTest := preload("res://tests/items_test.gd")
const Search := preload("res://modules/search/server.gd")
const Groups := preload("res://modules/groups/server.gd")
const EventsModule := preload("res://modules/events/server.gd")
const Guild := preload("res://modules/guild/server.gd")
const Bus := preload("res://modkit/events.gd")

var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ", message)


func context(viewer: String, friends: Array = []) -> Dictionary:
	return {"viewer": viewer, "friends": friends, "permissions": [], "rate": func(_k, _c, _w): return true}


func find(search, viewer: String, query: String, friends: Array = []) -> Dictionary:
	return search.handle("GET", "/v1/search/find?q=" + query.uri_encode(), {}, context(viewer, friends))


func _init() -> void:
	var api := IdentityTest.Api.new()
	var bus := Bus.new()
	var services := ItemsTest.FakeServices.new()
	services.services = {"core.api": api}
	var search := Search.new()
	check(search.module_start({"id": "search", "services": services, "config": {}, "events": bus}) == true, "search starts")
	# Players: exact name or ID only.
	check(find(search, "ann", "bob")["body"]["results"] == [{"kind": "player", "id": "bob", "title": "bob", "subtitle": "ID 100-0002"}], "an exact name finds a player")
	check(find(search, "ann", "100-0003")["body"]["results"][0]["id"] == "cat", "a User ID finds a player")
	check(find(search, "ann", "bo")["body"]["results"] == [], "part of a name finds nobody")
	check(find(search, "ann", "ann")["body"]["results"] == [], "you are not in your own results")
	api.blocked.append(["ann", "cat"])
	api.hidden.append("bob")
	check(find(search, "ann", "cat")["body"]["results"] == [] and find(search, "ann", "bob")["body"]["results"] == [], "blocked and hidden players are left out")
	api.blocked.clear(); api.hidden.clear()
	for bad: String in ["a", "x".repeat(41), "bad\u202ename"]:
		check(find(search, "ann", bad)["code"] == 400, "odd searches are refused: %s" % bad.left(12))
	# Groups and events, through their own modules.
	var groups := Groups.new()
	check(groups.module_start({"id": "groups", "services": services, "config": {}, "documents": ItemsTest.FakeStore.new(), "events": bus}) == true, "groups start")
	groups.handle("POST", "/v1/groups/create", {"name": "Iron Riders", "visibility": "public"}, context("bob"))
	groups.handle("POST", "/v1/groups/create", {"name": "Iron Secrets", "visibility": "invite"}, context("bob"))
	var calendar := EventsModule.new()
	check(calendar.module_start({"id": "events", "services": services, "config": {}, "documents": ItemsTest.FakeStore.new(), "events": bus}) == true, "events start")
	var later := int(Time.get_unix_time_from_system()) + 86400
	calendar.handle("POST", "/v1/events/create", {"title": "Iron Arena Night", "starts_at": later, "visibility": "friends"}, context("bob", ["ann"]))
	var found: Array = find(search, "ann", "iron", ["bob"])["body"]["results"]
	var titles: Array = found.map(func(r): return r["kind"] + ":" + r["title"])
	check("group:Iron Riders" in titles and not "group:Iron Secrets" in titles, "public groups are found, invite-only ones are not: %s" % str(titles))
	check("event:Iron Arena Night" in titles, "a friend's event is found")
	check(not "event:Iron Arena Night" in find(search, "cat", "iron")["body"]["results"].map(func(r): return r["kind"] + ":" + r["title"]), "a friends-only event is hidden from others")
	# Guilds: names that hold the query.
	var guild := Guild.new()
	guild.data["guilds"]["g1"] = {"id": "g1", "name": "Iron Wolves", "world": "Eternal", "members": {"a": {}, "b": {}}, "notice": "", "created": 0}
	bus.subscribe("guild", "search.query", guild._on_search)
	found = find(search, "ann", "wolves")["body"]["results"]
	check(found == [{"kind": "guild", "id": "g1", "title": "Iron Wolves", "subtitle": "2 members • Eternal"}], "guilds are found by name: %s" % str(found))
	# A noisy module is cleaned and capped.
	bus.subscribe("noisy", "search.query", func(_t, asked):
		for i in 20:
			asked["add"].call({"kind": "group", "id": "n%d" % i, "title": "Iron %d\u202e" % i, "subtitle": "x".repeat(200)})
		asked["add"].call({"kind": "weapon", "id": "w", "title": "Iron sword"})
		asked["add"].call("junk"))
	found = find(search, "ann", "iron", ["bob"])["body"]["results"]
	check(found.filter(func(r): return r["kind"] == "group").size() == 8 and found.all(func(r): return r["kind"] in Search.KINDS and r["subtitle"].length() <= 80 and not "\u202e" in r["title"]), "rows are cleaned and capped")
	check(search.handle("POST", "/v1/search/find", {}, context("ann"))["code"] == 404, "only GET")
	groups.module_stop({"id": "groups"})
	calendar.module_stop({"id": "events"})
	print("search test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
