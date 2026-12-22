extends SceneTree

# Friend presence: online, away, busy and invisible; who is in the world and what they play,
# hidden when their identity privacy says so; blocks; and working without identity.
# Run: godot --headless --path godot/server --script tests/presence_test.gd

const IdentityTest := preload("res://tests/identity_test.gd")
const ItemsTest := preload("res://tests/items_test.gd")
const Presence := preload("res://modules/presence/server.gd")
const Identity := preload("res://modules/identity/server.gd")
const Events := preload("res://modkit/events.gd")

var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ", message)


func context(viewer: String, friends: Array) -> Dictionary:
	return {"viewer": viewer, "friends": friends, "rate": func(_key, _count, _window): return true}


func _init() -> void:
	var api := IdentityTest.Api.new()
	var events := Events.new()
	var services := ItemsTest.FakeServices.new()
	services.services = {"core.api": api}
	var presence := Presence.new()
	check(presence.module_start({"id": "presence", "services": services, "config": {}, "events": events}) == true, "presence starts without identity")
	var beat := func(user: String, state: String) -> int:
		return int(presence.handle("POST", "/v1/presence/heartbeat", {"state": state}, context(user, []))["code"])
	var seen := func(viewer: String, friends: Array) -> Array:
		return presence.handle("GET", "/v1/presence/friends", {}, context(viewer, friends))["body"]["friends"]
	check(beat.call("bob", "busy") == 200, "busy is a state")
	check(seen.call("ann", ["bob"]) == [{"username": "bob", "state": "busy"}], "friends see busy")
	check(beat.call("bob", "sleeping") == 400, "unknown states are refused")
	events.publish("world.joined", {"user": "bob", "key": "Bram#b1", "name": "Bram", "class": "Warrior", "world": "Seasonal"})
	beat.call("bob", "online")
	check(seen.call("ann", ["bob"]) == [{"username": "bob", "state": "online", "in_game": true, "playing": {"character": "Bram", "world": "Seasonal"}}],
		"a friend in the world shows the character and world: %s" % str(seen.call("ann", ["bob"])))
	# With identity running, "playing: private" keeps the character and world hidden.
	var identity := Identity.new()
	check(identity.module_start({"id": "identity", "services": services, "config": {}, "documents": ItemsTest.FakeStore.new(), "events": events}) == true, "identity starts")
	services.services["identity.core"] = identity
	identity.handle("POST", "/v1/identity/privacy", {"playing": "private"}, context("bob", []))
	check(seen.call("ann", ["bob"]) == [{"username": "bob", "state": "online", "in_game": true}], "private playing shows only that they are in game")
	identity.handle("POST", "/v1/identity/privacy", {"playing": "friends"}, context("bob", []))
	check(seen.call("ann", ["bob"])[0].has("playing"), "friends-only playing is shown to friends")
	beat.call("bob", "invisible")
	check(seen.call("ann", ["bob"]) == [], "invisible hides even someone in the world")
	beat.call("bob", "online")
	events.publish("world.left", {"user": "bob", "key": "Bram#b1"})
	check(seen.call("ann", ["bob"]) == [{"username": "bob", "state": "online"}], "leaving the world clears in game")
	api.blocked.append(["ann", "bob"])
	check(seen.call("ann", ["bob"]) == [], "blocked players are never reported")
	events.publish("world.joined", {"name": "x"})
	presence.module_stop({})
	print("presence test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
