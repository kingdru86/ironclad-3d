extends SceneTree

# Player identity and its achievements part, on stand-ins for the core API and storage: records
# built only from game events, privacy per part, blocks, titles earned from milestones only,
# restart, damaged data and parts switched off.
# Run: godot --headless --path godot/server --script tests/identity_test.gd

const ItemsTest := preload("res://tests/items_test.gd")
const Identity := preload("res://modules/identity/server.gd")
const Achievements := preload("res://modules/identity/achievements/server.gd")
const Events := preload("res://modkit/events.gd")

var failures := 0


class Api:
	var ids := {"ann": "100-0001", "bob": "100-0002", "cat": "100-0003"}
	var blocked := []
	var hidden := []
	var friends := [["ann", "bob"]]

	func user_id_of(user: String) -> String:
		return str(ids.get(user, ""))

	func resolve_user(lookup: String) -> String:
		for user: String in ids:
			if user == lookup or ids[user] == lookup:
				return user
		return ""

	func is_blocked(a: String, b: String) -> bool:
		return [a, b] in blocked or [b, a] in blocked

	func can_view_profile(owner: String, _viewer: String) -> bool:
		return not owner in hidden

	func are_friends(a: String, b: String) -> bool:
		return [a, b] in friends or [b, a] in friends

	func card_of(user: String) -> Dictionary:
		return {"username": user, "user_id": user_id_of(user)}


class Rig:
	var api := Api.new()
	var store := ItemsTest.FakeStore.new()
	var events := Events.new()
	var services := ItemsTest.FakeServices.new()
	var identity
	var achievements


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ", message)


func _init() -> void:
	test_built_from_events()
	test_privacy_and_blocks()
	test_achievements_and_titles()
	test_restart_damage_and_parts()
	print("identity test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)


func start(store: ItemsTest.FakeStore = null, with_achievements := true) -> Rig:
	var rig := Rig.new()
	if store != null:
		rig.store = store
	rig.services.services = {"core.api": rig.api}
	rig.identity = Identity.new()
	var started: Variant = rig.identity.module_start({"id": "identity", "services": rig.services, "config": {}, "documents": rig.store, "events": rig.events})
	check(started == true, "identity starts: %s" % str(started))
	if with_achievements:
		rig.achievements = Achievements.new()
		check(rig.achievements.module_start({"id": "identity-achievements", "services": rig.services, "config": {}, "documents": rig.store, "events": rig.events}) == true, "achievements start")
	return rig


func context(viewer: String, friends: Array = []) -> Dictionary:
	return {"viewer": viewer, "friends": friends, "rate": func(_key, _count, _window): return true}


func view(rig: Rig, viewer: String, owner := "") -> Dictionary:
	var path := "/v1/identity/view" + ("" if owner.is_empty() else "?user_id=" + owner)
	return rig.identity.handle("GET", path, {}, context(viewer))


func play(rig: Rig) -> void:
	rig.events.publish("world.joined", {"user": "ann", "key": "Aria#a1", "name": "Aria", "class": "Archer", "world": "Seasonal"})
	rig.events.publish("combat.progress", {"user": "ann", "key": "Aria#a1", "level": 23})
	rig.events.publish("combat.progress", {"user": "ann", "key": "Aria#a1", "rebirths": 1})
	rig.events.publish("guild.membership", {"key": "Aria#a1", "guild": "g1", "name": "Iron Wolves", "rank": "officer"})
	rig.events.publish("items.worn", {"key": "Aria#a1", "worn": [{"slot": "weapon", "name": "Azure Longbow", "rarity": "rare", "color": "#66b6ff", "kind": "longbow"}]})
	rig.events.publish("appearance.look", {"key": "Aria#a1", "look": {"body": "female", "hair": "long", "hold": {"main": "bow"}}})
	rig.events.publish("appearance.look", {"key": "Aria#a1", "look": {"huge": "x".repeat(5000)}})


func test_built_from_events() -> void:
	var rig := start()
	var empty: Dictionary = view(rig, "ann")["body"]
	check(empty["ok"] and not empty.has("character") and not empty.has("guild") and not empty.has("playing"), "a player who never played shows only the account")
	play(rig)
	var mine: Dictionary = view(rig, "ann")["body"]
	check(mine["character"] == {"name": "Aria", "class": "Archer", "world": "Seasonal", "level": 23, "rebirths": 1}, "the last played character: %s" % str(mine.get("character")))
	check(mine["guild"] == {"name": "Iron Wolves", "rank": "officer"}, "its guild and rank")
	check(mine["worn"][0]["name"] == "Azure Longbow" and mine["worn"][0]["rarity"] == "rare", "what it wears")
	check(mine.get("look", {}).get("hold", {}).get("main") == "bow" and mine["look"]["body"] == "female", "how it looks, for the showcase (an oversized look is ignored)")
	check(mine["playing"]["game"] == "Ironclad: New World" and mine["playing"]["character"] == "Aria", "playing right now")
	check(mine["privacy"] == {}, "the owner sees their privacy settings (all public by default)")
	rig.events.publish("world.left", {"user": "ann", "key": "Aria#a1"})
	check(not view(rig, "ann")["body"].has("playing"), "leaving the world ends playing")
	rig.events.publish("guild.membership", {"key": "Aria#a1", "guild": "", "name": "", "rank": ""})
	check(not view(rig, "ann")["body"].has("guild"), "leaving the guild clears it, even without a username in the event")
	rig.events.publish("combat.progress", {"user": "zed", "key": "Ghost#x"})
	rig.events.publish("items.worn", {"key": "Unknown#y", "worn": "lots"})
	rig.events.publish("combat.progress", {"user": "ann", "key": "Aria#a1", "level": "high"})
	check(view(rig, "ann")["body"]["character"]["level"] == 23, "unknown players, unknown characters and bad values change nothing")
	check(rig.identity.handle("GET", "/v1/identity/nothing", {}, context("ann"))["code"] == 404, "unknown routes are 404")


func test_privacy_and_blocks() -> void:
	var rig := start()
	play(rig)
	check(view(rig, "cat", "ann")["body"].has("character") and not view(rig, "cat", "ann")["body"].has("privacy"), "others see public parts, never the settings")
	var saved: Dictionary = rig.identity.handle("POST", "/v1/identity/privacy", {"character": "friends", "guild": "private", "gear": "friends"}, context("ann"))
	check(saved["code"] == 200 and saved["body"]["privacy"]["guild"] == "private", "the owner saves privacy")
	var stranger: Dictionary = view(rig, "cat", "ann")["body"]
	check(not stranger.has("character") and not stranger.has("guild") and not stranger.has("worn") and stranger.has("playing"), "a stranger sees only public parts")
	var friend: Dictionary = view(rig, "bob", "100-0001")["body"]
	check(friend.has("character") and friend.has("worn") and not friend.has("guild"), "a friend (found by User ID) sees friends-only parts but not private ones")
	check(view(rig, "ann")["body"].has("guild"), "the owner always sees everything")
	for bad: Dictionary in [{"guild": "everyone"}, {"character": 3}]:
		check(rig.identity.handle("POST", "/v1/identity/privacy", bad, context("ann"))["code"] == 400, "bad privacy values are refused: %s" % str(bad))
	rig.api.blocked = [["ann", "cat"]]
	check(view(rig, "cat", "ann")["code"] == 404, "a block hides the player completely")
	rig.api.blocked = []
	rig.api.hidden = ["ann"]
	check(view(rig, "cat", "ann")["code"] == 404, "a hidden profile hides the identity")
	check(view(rig, "cat", "nobody")["code"] == 404, "unknown players are 404")


func test_achievements_and_titles() -> void:
	var rig := start()
	check(view(rig, "ann")["body"]["badges"] == [] and view(rig, "ann")["body"]["title"] == "", "no badges or title at first")
	rig.events.publish("activity.milestone", {"user": "ann", "kind": "progression", "milestone": "level", "value": 50})
	rig.events.publish("activity.milestone", {"user": "ann", "kind": "guild", "milestone": "guild_founded", "value": 1})
	rig.events.publish("activity.milestone", {"user": "ann", "kind": "progression", "milestone": "level", "value": 50})
	var badges: Array = view(rig, "ann")["body"]["badges"].map(func(b): return b["id"])
	check(badges == ["level_10", "level_50", "guild_founded"], "milestones award every badge they reach, once: %s" % str(badges))
	check(rig.identity.handle("POST", "/v1/identity/title", {"title": "level_140"}, context("ann"))["code"] == 400, "unearned titles are refused")
	check(rig.identity.handle("POST", "/v1/identity/title", {"title": "guild_joined"}, context("ann"))["code"] == 400, "badges without a title cannot be worn")
	check(rig.identity.handle("POST", "/v1/identity/title", {"title": 5}, context("ann"))["code"] == 400, "bad title values are refused")
	var worn: Dictionary = rig.identity.handle("POST", "/v1/identity/title", {"title": "level_50"}, context("ann"))
	check(worn["code"] == 200 and view(rig, "bob", "ann")["body"]["title"] == "the Veteran", "an earned title is worn and others see it")
	check(rig.identity.handle("POST", "/v1/identity/title", {"title": ""}, context("ann"))["code"] == 200 and view(rig, "ann")["body"]["title"] == "", "the title can be taken off")
	rig.events.publish("activity.milestone", {"user": "nobody", "milestone": "level", "value": 140})
	rig.events.publish("activity.milestone", {"user": "bob", "milestone": "level", "value": "140"})
	rig.events.publish("activity.milestone", {"user": "bob", "milestone": "pvp", "value": 99})
	check(view(rig, "bob")["body"]["badges"] == [], "unknown players, bad values and unknown milestones award nothing")
	# FEATURED: friends' recent badges, newest first; blocked or hidden friends are left out.
	var featured: Dictionary = rig.identity.handle("GET", "/v1/identity/featured", {}, context("bob", ["ann"]))
	check(featured["code"] == 200 and featured["body"]["featured"].size() >= 2 and featured["body"]["featured"].all(func(r): return r["username"] == "ann"), "friends' recent badges are featured")
	check(rig.identity.handle("GET", "/v1/identity/featured", {}, context("bob"))["body"]["featured"] == [], "only friends are featured")
	rig.api.blocked.append(["ann", "bob"])
	check(rig.identity.handle("GET", "/v1/identity/featured", {}, context("bob", ["ann"]))["body"]["featured"] == [], "blocked friends are not featured")
	rig.api.blocked.clear()


func test_restart_damage_and_parts() -> void:
	var rig := start()
	play(rig)
	rig.events.publish("activity.milestone", {"user": "ann", "milestone": "rebirth", "value": 1})
	var again := start(rig.store)
	check(view(again, "ann")["body"]["character"]["level"] == 23 and view(again, "ann")["body"]["badges"].size() == 1, "records and badges survive a restart")
	again.events.publish("guild.membership", {"key": "Aria#a1", "guild": "g2", "name": "Tide", "rank": "member"})
	check(view(again, "ann")["body"]["guild"]["name"] == "Tide", "character owners are remembered across restarts")
	again.store.docs["i1000001"] = {"characters": "broken"}
	check(view(again, "ann")["body"]["ok"] and not view(again, "ann")["body"].has("character"), "a damaged record reads as empty instead of failing")
	again.achievements.module_stop({})
	check(not view(again, "ann")["body"].has("badges") and again.identity.handle("POST", "/v1/identity/title", {"title": ""}, context("ann"))["code"] == 404, "without the achievements part there are no badges or title route")
	var broken := ItemsTest.FakeStore.new()
	broken.broken = true
	var refused := Identity.new()
	var services := ItemsTest.FakeServices.new()
	services.services = {"core.api": Api.new()}
	check(refused.module_start({"id": "identity", "services": services, "config": {}, "documents": broken}) is String, "an unreadable store stops the module instead of overwriting it")
	var lonely := Achievements.new()
	check(lonely.module_start({"id": "identity-achievements", "services": ItemsTest.FakeServices.new(), "config": {}, "documents": ItemsTest.FakeStore.new()}) is String, "achievements refuse to start without identity")
