extends SceneTree

# Each core service on its own: request field readers, the rate limiter, characters and friends.
# Run: AUTH_TEST_DIR=<empty dir> AUTH_STORAGE=json godot --headless --path godot/server --script tests/core_services_test.gd

const Fields := preload("res://core/request_fields.gd")
const RateLimiterType := preload("res://core/rate_limiter.gd")

var failures := 0
var service


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	var directory := OS.get_environment("AUTH_TEST_DIR")
	if directory.is_empty():
		printerr("AUTH_TEST_DIR is required; refusing to write into the source project")
		quit(1)
		return
	service = load("res://auth_http.gd").new()
	service.path = directory
	service.use_worker = false
	service.audit.configure(directory)
	DirAccess.make_dir_recursive_absolute(directory)
	test_fields()
	test_rate_limiter()
	test_characters_and_friends()
	test_events_and_module_api()
	service.free()
	if failures == 0:
		print("PASS: request fields, rate limiter, characters, friends, events and module API")
	quit(0 if failures == 0 else 1)


func test_fields() -> void:
	check(Fields.int_field({"n": 5}, "n") == 5 and Fields.int_field({"n": "7"}, "n") == 7, "int from int and numeric string")
	check(Fields.int_field({"n": {}}, "n", 3) == 3 and Fields.int_field({"n": [1]}, "n", 3) == 3 and Fields.int_field({"n": null}, "n", 3) == 3, "wrong types fall back")
	check(Fields.int_field({"n": 1.0e30}, "n", 9) == 9 and Fields.int_field({"n": INF}, "n", 9) == 9, "huge or infinite numbers fall back")
	check(Fields.bool_field({"b": true}, "b") and not Fields.bool_field({"b": "true"}, "b"), "bool accepts only real booleans")
	check(Fields.query_param("a=1&user_id=x%20y", "user_id") == "x y" and Fields.query_param("a=1", "b") == "", "query params")
	check(Fields.username_from({"username": "  ALICE  "}) == "alice" and Fields.username_from({"username": "x".repeat(500)}).length() == 64, "usernames are lowercased and capped")
	check(Fields.valid_username("abc") and not Fields.valid_username("ab") and not Fields.valid_username("bad name"), "username rules")
	check(Fields.clean_device("Pixel\n\u0007 8") == "Pixel 8" or Fields.clean_device("Pixel\n8") == "Pixel8", "device labels lose control characters")
	check(Fields.bearer_token(PackedStringArray(["Authorization: Bearer abc "])) == "abc", "bearer token")


func test_rate_limiter() -> void:
	var limiter := RateLimiterType.new()
	check(limiter.allow("k", 2, 60) and limiter.allow("k", 2, 60) and not limiter.allow("k", 2, 60), "limit enforced")
	check(limiter.allow("other", 2, 60), "buckets are independent")
	check(not limiter.allow("k", 2, 60, false), "peeking does not consume but still reports a full bucket")
	limiter.forget("k")
	check(limiter.allow("k", 2, 60), "forget resets a bucket")
	for index in RateLimiterType.MAX_BUCKETS + 50:
		limiter.allow("bulk-%d" % index, 1, 3600)
	check(limiter.buckets.size() <= RateLimiterType.MAX_BUCKETS + 50, "bucket table stays bounded")


func register(name: String) -> String:
	var reply: Dictionary = service._handle_register({"username": name, "password": "Core-service-pass-1", "device": name})
	assert(reply.code == 200)
	return str(reply.body.token)


func call_as(token: String, method: String, endpoint: String, body := {}) -> Dictionary:
	return service._route(method, endpoint, PackedStringArray(["Authorization: Bearer " + token]), body)


func test_characters_and_friends() -> void:
	service.ctx.register_limit_per_hour = 1000
	var alice := register("alice")
	var bob := register("bob")
	var added := call_as(alice, "POST", "/v1/characters", {"name": "Aria", "class": "Sorcerer", "payload": {"level": 1}})
	check(added.code == 200 and added.body.characters.size() == 1, "character created")
	check(added.body.characters[0].world == "Eternal", "a character without a version plays Eternal")
	check(call_as(alice, "POST", "/v1/characters", {"name": "Odd", "world": "Hardcore"}).code == 400, "an unknown game version is refused")
	check(call_as(alice, "POST", "/v1/characters", {"name": "", "class": "Sorcerer"}).code == 400, "empty name refused")
	check(call_as(alice, "POST", "/v1/characters", {"name": "x".repeat(60)}).body.characters[-1].name.length() == 24, "long names are trimmed to 24")
	check(call_as(alice, "POST", "/v1/characters", {"name": "Big", "payload": {"blob": "z".repeat(5000)}}).code == 400, "oversized payload refused")
	check(call_as(alice, "POST", "/v1/characters", {"name": "ARIA", "class": "Archer"}).code == 400, "a second character with the same name is refused")
	var seasonal := call_as(alice, "POST", "/v1/characters", {"name": "Sea", "class": "Archer", "world": "Seasonal"})
	check(seasonal.code == 200 and seasonal.body.characters[-1].world == "Seasonal", "a character keeps the version it was made for")
	for name in ["Bo", "Cy", "Di"]:
		call_as(alice, "POST", "/v1/characters", {"name": name, "class": "Cleric"})
	var full := call_as(alice, "POST", "/v1/characters", {"name": "Ed", "class": "Cleric"})
	check(full.code == 400 and call_as(alice, "GET", "/v1/characters", {}).body.characters.size() == 5, "an account keeps at most 5 characters")
	check(call_as(alice, "POST", "/v1/characters", {"name": "Odd", "payload": [1, 2]}).code == 400, "non-object payload refused")
	for index in 12:
		call_as(alice, "POST", "/v1/characters", {"name": "Hero%d" % index})
	check(call_as(alice, "GET", "/v1/characters").body.characters.size() == 5, "character count stays capped at 5")
	var old_id: String = call_as(alice, "GET", "/v1/characters").body.characters.filter(func(c): return c.name == "Bo")[0].id
	var removed := call_as(alice, "POST", "/v1/characters/delete", {"name": "Bo"})
	check(removed.code == 200 and removed.body.characters.size() == 4 and not removed.body.characters.any(func(c): return c.name == "Bo"), "a character can be deleted")
	check(call_as(alice, "POST", "/v1/characters/delete", {"name": "Nobody"}).code == 404, "deleting a character the account lacks is refused")
	var again := call_as(alice, "POST", "/v1/characters", {"name": "Bo", "class": "Archer"})
	var new_id: String = again.body.characters.filter(func(c): return c.name == "Bo")[0].id
	check(again.code == 200 and new_id.length() == 16 and new_id != old_id, "the freed slot can be reused, and the new Bo gets a new id (so it starts fresh)")

	var bob_id := str(service.accounts["bob"].user_id)
	check(call_as(alice, "POST", "/v1/friends/request", {"user_id": bob_id}).code == 200, "friend request sent")
	call_as(alice, "POST", "/v1/friends/request", {"user_id": bob_id})
	check(service.accounts["bob"].requests.size() == 1, "repeated requests are not duplicated")
	check(call_as(alice, "POST", "/v1/friends/request", {"user_id": str(service.accounts["alice"].user_id)}).code == 404, "cannot befriend yourself")
	var alice_id := str(service.accounts["alice"].user_id)
	check(call_as(bob, "POST", "/v1/friends/respond", {"user_id": alice_id, "accept": true}).body.accepted == true, "request accepted")
	check(service.ctx.friends.are_friends("alice", "bob") and service.ctx.friends.are_friends("bob", "alice"), "friendship is mutual")
	check(call_as(bob, "POST", "/v1/friends/respond", {"user_id": alice_id, "accept": true}).code == 404, "answered requests cannot be answered twice")


func test_events_and_module_api() -> void:
	var heard: Array = []
	service.ctx.modules.host.events.subscribe("test", "*", func(topic: String, payload: Dictionary) -> void: heard.append([topic, payload]))
	var carol := register("carol")
	var topics: Array = heard.map(func(entry: Array) -> String: return entry[0])
	check(topics.has("account.registered") and topics.has("account.signed_in"), "registration announces itself")
	check(not JSON.stringify(heard).contains("password") and not JSON.stringify(heard).contains(carol), "events never carry secrets or tokens")
	call_as(carol, "POST", "/v1/profile", {"display_name": "Carol"})
	check(heard.any(func(entry: Array) -> bool: return entry[0] == "profile.updated"), "profile update announces itself")
	var api = load("res://core/module_api.gd").new(service.ctx)
	check(api.account_exists("carol") and not api.account_exists("nobody"), "module API sees accounts exist")
	check(api.can_view_profile("carol", "carol") and not api.can_view_profile("carol", "nobody"), "module API applies the visibility rule")
	check(api.rate_allow("probe", 1, 60) and not api.rate_allow("probe", 1, 60), "module API shares the limiter")
	call_as(carol, "POST", "/v1/characters", {"name": "Sela", "class": "Cleric", "world": "Seasonal"})
	call_as(carol, "POST", "/v1/characters", {"name": "Etta", "class": "Cleric"})
	var moved: Variant = api.move_characters("Seasonal", "Eternal")
	var worlds: Array = api.characters_of("carol").map(func(c): return c["world"])
	check(moved is Array and moved.any(func(m): return m["name"] == "Sela" and m["user"] == "carol") and not "Seasonal" in worlds, "module API moves a version's characters to Eternal: %s" % str(worlds))
	check(api.move_characters("Seasonal", "Eternal") == [] and api.move_characters("Eternal", "Hardcore") == null and api.move_characters("Blitz", "Blitz") == null, "nothing to move gives [], bad versions give null")
