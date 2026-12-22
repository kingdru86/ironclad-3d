extends SceneTree

# Parties: invites only to friends, accepting and declining, JOIN PARTY on open parties with room,
# leaders kicking and closing, leaving and handing over the lead, blocks, full parties,
# expired invites, odd input and the service other modules use.
# Run: godot --headless --path godot/server --script tests/party_test.gd

const IdentityTest := preload("res://tests/identity_test.gd")
const ItemsTest := preload("res://tests/items_test.gd")
const Party := preload("res://modules/party/server.gd")
const Events := preload("res://modkit/events.gd")

var failures := 0
var party
var api
var friends := {"ann": ["bob", "cat", "dan", "eve"], "bob": ["ann", "cat"], "cat": ["ann", "bob"], "dan": ["ann"], "eve": ["ann"]}


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ", message)


func call_route(viewer: String, route: String, body := {}) -> Dictionary:
	var context := {"viewer": viewer, "friends": friends.get(viewer, []), "rate": func(_key, _count, _window): return true}
	return party.handle("GET" if route == "state" else "POST", "/v1/party/" + route, body, context)


func members(viewer: String) -> Array:
	var shown: Variant = call_route(viewer, "state")["body"]["party"]
	return [] if shown == null else shown["members"].map(func(m): return m["username"])


func _init() -> void:
	api = IdentityTest.Api.new()
	var events := Events.new()
	var services := ItemsTest.FakeServices.new()
	services.services = {"core.api": api}
	var notes: Array = []
	events.subscribe("test", "notify.send", func(_t, payload): notes.append(payload))
	party = Party.new()
	check(party.module_start({"id": "party", "services": services, "config": {"max_members": 3}, "events": events}) == true, "party starts")
	check(call_route("ann", "state")["body"] == {"ok": true, "party": null, "invites": [], "joinable": []}, "nobody starts in a party")
	check(call_route("ann", "invite", {"username": "zed"})["code"] == 400, "only friends can be invited")
	check(call_route("ann", "invite", {"username": "bob"})["code"] == 200, "inviting a friend")
	check(members("ann") == ["ann"] and notes.back() == {"to": "bob", "kind": "group", "text": "ann invited you to a party."}, "inviting starts a party and notifies")
	var invites: Array = call_route("bob", "state")["body"]["invites"]
	check(invites.size() == 1 and invites[0]["from"] == "ann", "the invite waits for bob")
	check(call_route("bob", "answer", {"party": invites[0]["party"], "accept": true})["code"] == 200 and members("ann") == ["ann", "bob"], "accepting joins")
	check(call_route("bob", "answer", {"party": invites[0]["party"], "accept": true})["code"] == 404, "an invite is used once")
	events.publish("world.joined", {"user": "bob", "key": "Bram#b1", "name": "Bram", "class": "Warrior", "world": "Seasonal"})
	var bob_row: Dictionary = call_route("ann", "state")["body"]["party"]["members"][1]
	check(bob_row["in_game"] and bob_row["character"] == "Bram" and bob_row["world"] == "Seasonal" and not bob_row["leader"], "members show their character and world")
	check(call_route("cat", "state")["body"]["joinable"] == ["ann", "bob"], "friends in an open party with room can be joined")
	# JOIN PARTY: cat is friends with bob.
	check(call_route("cat", "join", {"username": "bob"})["code"] == 200 and members("ann").size() == 3, "a friend's open party can be joined")
	check(call_route("dan", "join", {"username": "ann"})["code"] == 409, "a full party cannot be joined")
	check(call_route("ann", "invite", {"username": "dan"})["code"] == 409, "a full party cannot invite")
	check(call_route("bob", "kick", {"username": "cat"})["code"] == 403, "only the leader kicks")
	check(call_route("ann", "kick", {"username": "cat"})["code"] == 200 and members("ann") == ["ann", "bob"], "the leader kicks")
	check(call_route("bob", "open", {"open": false})["code"] == 403 and call_route("ann", "open", {"open": false})["code"] == 200, "the leader closes the party")
	check(call_route("cat", "join", {"username": "bob"})["code"] == 404, "a closed party cannot be joined")
	call_route("ann", "open", {"open": true})
	api.blocked.append(["cat", "ann"])
	check(call_route("cat", "join", {"username": "bob"})["code"] == 404, "blocked players cannot join")
	api.blocked = [["bob", "dan"]]
	check(call_route("ann", "invite", {"username": "dan"})["code"] == 400, "nobody blocked by a member is invited")
	api.blocked.clear()
	# The leader leaves: bob leads; then bob alone ends the party.
	check(call_route("cat", "join", {"username": "bob"})["code"] == 200, "cat joins again")
	check(call_route("ann", "leave")["code"] == 200 and call_route("bob", "state")["body"]["party"]["leader"] == "bob", "the next member leads")
	call_route("cat", "leave")
	check(members("bob") == [] and party.members_of("bob") == [], "a party of one ends")
	check(call_route("bob", "leave")["code"] == 404, "leaving with no party")
	# Declining and expiry.
	call_route("ann", "invite", {"username": "eve"})
	var to_eve: String = call_route("eve", "state")["body"]["invites"][0]["party"]
	check(call_route("eve", "answer", {"party": to_eve, "accept": false})["code"] == 200 and members("eve") == [], "declining")
	call_route("ann", "invite", {"username": "dan"})
	party.invite_seconds = -1
	check(call_route("dan", "state")["body"]["invites"] == [], "invites expire")
	party.invite_seconds = 300
	call_route("ann", "invite", {"username": "dan"})
	var to_dan: String = call_route("dan", "state")["body"]["invites"][0]["party"]
	call_route("dan", "answer", {"party": to_dan, "accept": true})
	check(party.members_of("dan") == ["ann", "dan"], "the service lists members")
	for bad: Variant in [{"username": 5}, {"username": "x".repeat(100)}, {}]:
		check(call_route("ann", "invite", bad)["code"] == 400, "odd invites are refused: %s" % str(bad).left(40))
	check(call_route("dan", "answer", {"party": to_dan, "accept": "yes"})["code"] == 404 and call_route("ann", "open", {"open": 1})["code"] == 400, "odd answers are refused")
	check(call_route("ann", "nonsense")["code"] == 404, "unknown routes")
	party.module_stop({})
	check(party.members_of("ann") == [], "stopping ends every party")
	print("party test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
