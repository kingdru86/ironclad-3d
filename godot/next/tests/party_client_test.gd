extends SceneTree

## The party client: the HUD list (solo, then members' characters), LEAVE / kick / open sending
## the right routes, invites answered, odd replies ignored, and no party actions once off.

var failures := 0


class FakeTransport:
	extends RefCounted
	signal completed(result: Dictionary)
	var session_token := "token"
	var calls: Array = []

	func call_module(path: String, body: Dictionary = {}, _method := 2) -> void:
		calls.append([path, body])


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func _initialize() -> void:
	call_deferred("verify")


func verify() -> void:
	var Provider = load("res://modules/party/provider.gd")
	var party = Provider.new()
	var transport := FakeTransport.new()
	var context := {"transport": transport, "account": {"username": "ann"}}
	var hud: Control = party.build_hud(context)
	root.add_child(hud)
	await process_frame
	check(transport.calls.back()[0] == "/v1/party/state", "asks for the party")
	check(hud.find_children("*", "Label", true, false)[0].text.begins_with("Solo expedition"), "solo shows Solo expedition")
	transport.completed.emit({"ok": true, "path": "/v1/party/state", "party": {"id": "p1", "leader": "ann", "open": true, "max": 4,
		"members": [{"username": "ann", "leader": true, "in_game": true, "character": "Aria", "class": "Archer"}, {"username": "bob", "in_game": true, "character": "Bram", "class": "Warrior"}]},
		"invites": [], "joinable": []})
	await process_frame
	var texts: Array = hud.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()).map(func(l): return l.text)
	check(texts == ["♛ Aria  Archer", "Bram  Warrior"], "the HUD lists characters: %s" % str(texts))
	var rail: Control = party.build_rail(context)
	root.add_child(rail)
	await process_frame
	transport.calls.clear()
	rail.find_child("Member_bob", true, false).find_children("*", "Button", true, false)[0].pressed.emit()
	rail.find_child("PartyOpen", true, false).toggled.emit(false)
	rail.find_child("LeaveParty", true, false).pressed.emit()
	check(transport.calls == [["/v1/party/kick", {"username": "bob"}], ["/v1/party/open", {"open": false}], ["/v1/party/leave", {}]], "kick, close and leave: %s" % str(transport.calls))
	transport.completed.emit({"ok": true, "path": "/v1/party/state", "party": null, "invites": [{"party": "p9", "from": "cat", "size": 2}, "odd"], "joinable": "odd"})
	await process_frame
	check(party.invites.size() == 1 and party.joinable == [], "odd replies are ignored")
	transport.calls.clear()
	rail.find_child("PartyInvite", true, false).find_children("*", "Button", true, false)[0].pressed.emit()
	check(transport.calls == [["/v1/party/answer", {"party": "p9", "accept": true}]], "accepting an invite")
	transport.completed.emit({"ok": false, "path": "/v1/party/join", "error": "That party is full."})
	await process_frame
	check(party.message == "That party is full." and rail.find_children("*", "Label", true, false).any(func(l): return l.text == "That party is full."), "refusals are shown")
	check(party.friend_actions({"transport": transport, "account": {"username": "ann"}, "username": "cat"}).map(func(a): return a[0]) == ["Invite to party"], "a friend not in a joinable party can be invited")
	party.module_disable(null)
	check(party.transport == null and party.party == null, "switching off forgets the party")
	hud.queue_free()
	rail.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
