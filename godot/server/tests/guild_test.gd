extends SceneTree

# Guilds and guild chat on stand-in realtime, world and storage (from items_test.gd).
# Run: godot --headless --path godot/server --script tests/guild_test.gd

const ItemsTest := preload("res://tests/items_test.gd")
const Guild := preload("res://modules/guild/server.gd")
const Chat := preload("res://modules/guild/chat/server.gd")
const Events := preload("res://modkit/events.gd")

var failures := 0


class World extends ItemsTest.FakeWorld:
	var names := {}
	var worlds := {}

	func name_of(peer_id: int) -> String:
		return str(names.get(peer_id, "Hero%d" % peer_id))

	func class_of(_peer_id: int) -> String:
		return "Warrior"

	func user_of(peer_id: int) -> String:
		return "user%d" % peer_id

	func world_of(peer_id: int) -> String:
		return str(worlds.get(peer_id, "Eternal"))

	func peer_named(name: String) -> int:
		for peer_id: int in here:
			if name_of(peer_id).to_lower() == name.to_lower():
				return peer_id
		return -1


class Rig:
	var realtime := ItemsTest.FakeRealtime.new()
	var world := World.new()
	var services := ItemsTest.FakeServices.new()
	var store := ItemsTest.FakeStore.new()
	var events := Events.new()
	var guild
	var chat
	var notices: Array = []


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ", message)


func _init() -> void:
	test_found_and_invite()
	test_ranks()
	test_versions_and_limits()
	test_chat()
	test_restart_and_broken_store()
	print("guild test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)


func start(store: ItemsTest.FakeStore = null, max_members := 50) -> Rig:
	var rig := Rig.new()
	if store != null:
		rig.store = store
	rig.services.services = {"core.realtime": rig.realtime, "world.players": rig.world}
	rig.guild = Guild.new()
	var started: Variant = rig.guild.module_start({"id": "guild", "services": rig.services, "config": {"max_members": max_members},
		"documents": rig.store, "events": rig.events})
	if started != true:
		rig.guild = null
		return rig
	rig.chat = Chat.new()
	check(rig.chat.module_start({"id": "guild-chat", "services": rig.services, "config": {}}) == true, "guild chat starts")
	rig.events.subscribe("test", "notify.send", func(_topic, payload): rig.notices.append(payload))
	return rig


func enter(rig: Rig, peer_id: int, name: String, world := "Eternal") -> void:
	rig.world.here[peer_id] = "key_" + name
	rig.world.names[peer_id] = name
	rig.world.worlds[peer_id] = world
	check(rig.guild.realtime_join(peer_id, "user%d" % peer_id, {"op": "join"}) == true, "%s joins the guild channel" % name)


## Sends an op as `peer_id`, past the per-player op rate limit.
func ask(rig: Rig, peer_id: int, message: Dictionary) -> void:
	rig.guild.players[peer_id]["op_ms"] = -100000
	rig.guild.realtime_message(peer_id, "user%d" % peer_id, message)


func view(rig: Rig, peer_id: int) -> Dictionary:
	return rig.realtime.last(peer_id, "guild")


func denied(rig: Rig, peer_id: int) -> String:
	return str(rig.realtime.last(peer_id, "denied").get("reason", ""))


func names_in(rig: Rig, peer_id: int) -> Array:
	var shown: Variant = view(rig, peer_id).get("guild")
	return [] if shown == null else shown["members"].map(func(m: Dictionary) -> String: return "%s:%s" % [m["name"], m["rank"]])


func test_found_and_invite() -> void:
	var rig := start()
	enter(rig, 1, "Aria")
	enter(rig, 2, "Bram")
	check(view(rig, 1)["guild"] == null and view(rig, 1)["max"] == 50, "a new character has no guild")
	ask(rig, 1, {"op": "create", "name": "x"})
	check(denied(rig, 1) == "name", "too-short names are refused")
	ask(rig, 1, {"op": "create", "name": "Iron\u202eClad"})
	check(denied(rig, 1) == "name", "names with direction overrides are refused")
	var milestones: Array = []
	rig.events.subscribe("test", "activity.milestone", func(_topic, payload): milestones.append(payload))
	ask(rig, 1, {"op": "create", "name": "  Iron   Wolves "})
	check(view(rig, 1)["guild"]["name"] == "Iron Wolves" and view(rig, 1)["rank"] == "leader", "founding makes you leader, spaces tidied")
	ask(rig, 2, {"op": "create", "name": "iron wolves"})
	check(denied(rig, 2) == "taken", "guild names are unique in any letter case")
	ask(rig, 2, {"op": "invite", "name": "Aria"})
	check(denied(rig, 2) == "no_guild", "only guild members invite")
	ask(rig, 1, {"op": "invite", "name": "Nobody"})
	check(denied(rig, 1) == "offline", "only characters online can be invited")
	ask(rig, 1, {"op": "invite", "name": "bram"})
	check(rig.realtime.last(2, "invited").get("name") == "Iron Wolves" and view(rig, 2)["invites"].size() == 1, "the invite reaches Bram")
	check(rig.notices.size() == 1 and rig.notices[0]["to"] == "user2" and rig.notices[0]["kind"] == "group", "the invite is also a notification")
	ask(rig, 1, {"op": "invite", "name": "Bram"})
	check(denied(rig, 1) == "invited", "one invite per guild at a time")
	ask(rig, 2, {"op": "accept", "guild": "g99"})
	check(denied(rig, 2) == "no_invite", "only invited guilds can be accepted")
	ask(rig, 2, {"op": "accept", "guild": view(rig, 2)["invites"][0]["guild"]})
	check(names_in(rig, 1) == ["Aria:leader", "Bram:member"], "Bram joins as a member and Aria sees it: %s" % str(names_in(rig, 1)))
	check(view(rig, 2)["invites"].is_empty(), "the used invite is gone")
	check(milestones.map(func(m): return [m["user"], m["kind"], m["title"]]) == [["user1", "guild", "Founded Iron Wolves"], ["user2", "guild", "Joined Iron Wolves"]],
		"founding and joining are published as milestones: %s" % str(milestones))
	check(view(rig, 1)["guild"]["members"].all(func(m): return m["online"]), "online members are marked")
	rig.guild.realtime_leave(2, "user2")
	check(not view(rig, 1)["guild"]["members"][1]["online"], "a member leaving the world shows as offline")


func test_ranks() -> void:
	var rig := start()
	enter(rig, 1, "Aria")
	enter(rig, 2, "Bram")
	enter(rig, 3, "Cass")
	enter(rig, 4, "Dov")
	ask(rig, 1, {"op": "create", "name": "Forge"})
	for peer in [2, 3, 4]:
		ask(rig, 1, {"op": "invite", "name": rig.world.names[peer]})
		ask(rig, peer, {"op": "accept", "guild": "g1"})
	ask(rig, 2, {"op": "kick", "name": "Cass"})
	check(denied(rig, 2) == "rank" and names_in(rig, 1).size() == 4, "members cannot remove anyone")
	ask(rig, 2, {"op": "notice", "text": "hi"})
	check(denied(rig, 2) == "rank", "members cannot write the notice")
	ask(rig, 1, {"op": "promote", "name": "Bram"})
	check("Bram:officer" in names_in(rig, 1), "the leader promotes")
	ask(rig, 2, {"op": "promote", "name": "Cass"})
	check(denied(rig, 2) == "rank", "officers cannot promote")
	ask(rig, 2, {"op": "notice", "text": "Meet at the forge"})
	check(view(rig, 3)["guild"]["notice"] == "Meet at the forge", "officers write the notice")
	ask(rig, 2, {"op": "notice", "text": "x".repeat(121)})
	check(denied(rig, 2) == "text", "long notices are refused")
	ask(rig, 2, {"op": "kick", "name": "Aria"})
	check(denied(rig, 2) == "rank", "officers cannot remove the leader")
	ask(rig, 2, {"op": "kick", "name": "Cass"})
	check(not "Cass:member" in names_in(rig, 1) and view(rig, 3)["guild"] == null, "officers remove members, who see it at once")
	ask(rig, 1, {"op": "leave"})
	check(denied(rig, 1) == "leader_leave", "the leader cannot just leave a guild with members")
	ask(rig, 1, {"op": "transfer", "name": "Dov"})
	check("Dov:leader" in names_in(rig, 1) and "Aria:officer" in names_in(rig, 1), "the leader hands the guild on and becomes an officer")
	ask(rig, 1, {"op": "leave"})
	check(view(rig, 1)["guild"] == null and names_in(rig, 4).size() == 2, "an officer leaves")
	ask(rig, 2, {"op": "disband"})
	check(denied(rig, 2) == "rank", "only the leader disbands")
	ask(rig, 4, {"op": "disband"})
	check(view(rig, 2)["guild"] == null and view(rig, 4)["guild"] == null and rig.guild.data["guilds"].is_empty(), "disbanding ends the guild for everyone")
	enter(rig, 5, "Eli")
	ask(rig, 5, {"op": "create", "name": "Solo"})
	ask(rig, 5, {"op": "leave"})
	check(view(rig, 5)["guild"] == null and rig.guild.data["guilds"].is_empty(), "the last member leaving disbands the guild")


func test_versions_and_limits() -> void:
	var rig := start(null, 2)
	enter(rig, 1, "Aria")
	enter(rig, 2, "Bram", "Seasonal")
	enter(rig, 3, "Cass")
	enter(rig, 4, "Dov")
	ask(rig, 1, {"op": "create", "name": "Eternals"})
	check(view(rig, 1)["guild"]["world"] == "Eternal", "a guild takes its founder's version")
	ask(rig, 1, {"op": "invite", "name": "Bram"})
	check(denied(rig, 1) == "version", "Seasonal characters cannot join an Eternal guild")
	ask(rig, 1, {"op": "invite", "name": "Cass"})
	ask(rig, 1, {"op": "invite", "name": "Dov"})
	ask(rig, 3, {"op": "accept", "guild": "g1"})
	ask(rig, 4, {"op": "accept", "guild": "g1"})
	check(denied(rig, 4) == "guild_full" and names_in(rig, 1).size() == 2, "a full guild takes nobody more")
	ask(rig, 4, {"op": "decline", "guild": "g1"})
	check(view(rig, 4)["invites"].is_empty(), "declining removes the invite")
	ask(rig, 1, {"op": "dance"})
	check(denied(rig, 1) == "op", "unknown ops are refused")
	rig.guild.players[1]["op_ms"] = Time.get_ticks_msec()
	rig.guild.realtime_message(1, "user1", {"op": "view"})
	check(denied(rig, 1) == "busy", "ops faster than the limit are refused")


func test_chat() -> void:
	var rig := start()
	enter(rig, 1, "Aria")
	enter(rig, 2, "Bram")
	enter(rig, 3, "Cass")
	ask(rig, 3, {"op": "chat", "text": "hello"})
	check(denied(rig, 3) == "no_guild", "chat needs a guild")
	ask(rig, 1, {"op": "create", "name": "Forge"})
	ask(rig, 1, {"op": "invite", "name": "Bram"})
	ask(rig, 2, {"op": "accept", "guild": "g1"})
	ask(rig, 2, {"op": "chat", "text": "  for the forge  "})
	var line := rig.realtime.last(1, "chat")
	check(line.get("from") == "Bram" and line.get("text") == "for the forge" and line.get("rank") == "member", "members' lines reach the guild")
	check(rig.realtime.ops(3, "chat").is_empty(), "people outside the guild do not see guild chat")
	ask(rig, 2, {"op": "chat", "text": "again"})
	check(denied(rig, 2) == "busy", "one line a second")
	rig.chat._last_line.clear()
	ask(rig, 2, {"op": "chat", "text": "bad\u0007"})
	check(denied(rig, 2) == "text", "control characters are refused")
	rig.chat.module_stop({})
	ask(rig, 1, {"op": "chat", "text": "hi"})
	check(denied(rig, 1) == "op", "with the chat part off, chat is an unknown op")


func test_restart_and_broken_store() -> void:
	var rig := start()
	enter(rig, 1, "Aria")
	enter(rig, 2, "Bram")
	ask(rig, 1, {"op": "create", "name": "Forge"})
	ask(rig, 1, {"op": "invite", "name": "Bram"})
	var again := start(rig.store)
	enter(again, 1, "Aria")
	enter(again, 2, "Bram")
	check(view(again, 1)["guild"]["name"] == "Forge" and view(again, 2)["invites"].size() == 1, "guilds and invites survive a restart")
	ask(again, 1, {"op": "create", "name": "Other"})
	check(denied(again, 1) == "in_guild", "one guild per character")
	var odd := ItemsTest.FakeStore.new()
	odd.docs["guilds"] = {"next": 3, "guilds": {"g1": {"id": "g1", "name": "Good", "world": "Eternal", "notice": "",
		"members": {"key_Aria": {"name": "Aria", "class": "Warrior", "rank": "leader"}}},
		"g2": {"id": "g2", "members": {"x": {"rank": "king"}}}, "g3": "junk"}, "invites": {"k": [5, {"guild": "g1"}]}}
	var cleaned := start(odd)
	check(cleaned.guild.data["guilds"].keys() == ["g1"] and cleaned.guild.data["invites"]["k"].is_empty(), "damaged saved guilds and invites are skipped, good ones kept")
	var broken := ItemsTest.FakeStore.new()
	broken.broken = true
	var refused := Guild.new()
	var services := ItemsTest.FakeServices.new()
	services.services = {"core.realtime": ItemsTest.FakeRealtime.new(), "world.players": World.new()}
	check(refused.module_start({"id": "guild", "services": services, "config": {}, "documents": broken}) is String, "an unreadable save stops the module instead of being overwritten")
