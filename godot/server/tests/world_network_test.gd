extends SceneTree

# The realtime channel and the world-network module, end to end over real UDP sockets:
# sign-in, joining with a character, seeing each other move, the server rejecting
# impossible movement, saved locations, duplicate sign-ins, revoked sessions, abuse
# limits and switching the module off.
# Run: AUTH_TEST_DIR=<empty dir> godot --headless --path godot/server --script tests/world_network_test.gd

const RealtimeType := preload("res://core/realtime_service.gd")

var failures := 0
var service
var realtime
var port := 0


## A minimal test client: one ENet connection that collects every message it receives.
class Client:
	var host := ENetConnection.new()
	var peer: ENetPacketPeer
	var inbox: Array = []
	var connected := false
	var disconnected := false

	func _init(port: int) -> void:
		host.create_host(1, 2)
		peer = host.connect_to_host("127.0.0.1", port, 2)

	func poll() -> void:
		if disconnected:
			return
		for _guard in 64:
			var event: Array = host.service(0)
			match event[0]:
				ENetConnection.EVENT_NONE, ENetConnection.EVENT_ERROR:
					return
				ENetConnection.EVENT_CONNECT:
					connected = true
				ENetConnection.EVENT_DISCONNECT:
					disconnected = true
					return
				ENetConnection.EVENT_RECEIVE:
					var parsed: Variant = JSON.parse_string(peer.get_packet().get_string_from_utf8())
					if parsed is Dictionary:
						inbox.append(parsed)

	func send(message: Dictionary, reliable := true) -> void:
		peer.send(0 if reliable else 1, JSON.stringify(message).to_utf8_buffer(), ENetPacketPeer.FLAG_RELIABLE if reliable else 0)

	func send_raw(bytes: PackedByteArray) -> void:
		peer.send(0, bytes, ENetPacketPeer.FLAG_RELIABLE)

	## The newest message with this channel and op, or {}.
	func last(channel: String, op: String) -> Dictionary:
		for index in range(inbox.size() - 1, -1, -1):
			if inbox[index].get("ch") == channel and inbox[index].get("op") == op:
				return inbox[index]
		return {}

	func close() -> void:
		if not disconnected:
			peer.peer_disconnect_now()
		host.destroy()
		disconnected = true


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
	DirAccess.make_dir_recursive_absolute(directory)
	OS.set_environment("HTTP_MODULE_CATALOG", directory.path_join("catalog.json"))
	var catalog := FileAccess.open(directory.path_join("catalog.json"), FileAccess.WRITE)
	catalog.store_string(JSON.stringify(["res://modules/world-network/manifest.json", "res://modules/combat/manifest.json", "res://modules/combat/classes/manifest.json", "res://modules/combat/critical/manifest.json", "res://modules/combat/attack-speed/manifest.json", "res://modules/combat/progression/manifest.json"]))
	catalog.close()
	service = load("res://auth_http.gd").new()
	service.path = directory
	service.use_worker = false
	service.audit.configure(directory)
	service.ctx.register_limit_per_hour = 1000
	realtime = service.ctx.realtime
	service.ctx.modules.core_services = {"core.api": load("res://core/module_api.gd").new(service.ctx), "core.realtime": realtime}
	service.ctx.modules.start(directory)
	test_plain_needs_permission()
	randomize()
	for attempt in 10:
		if realtime.start(20000 + randi() % 30000, null, true, 32):
			break
	port = realtime.port()
	check(port > 0, "realtime port opened")
	test_endpoint()
	test_world()
	realtime.stop()
	service.free()
	if failures == 0:
		print("PASS: realtime channel and world network")
	quit(0 if failures == 0 else 1)


func register(name: String) -> String:
	var reply: Dictionary = service._handle_register({"username": name, "password": "World-network-pass-1", "device": name})
	return str(reply.body.token)


func call_as(token: String, method: String, endpoint: String, body := {}) -> Dictionary:
	return service._route(method, endpoint, PackedStringArray(["Authorization: Bearer " + token]), body)


## Runs the server and the clients for `seconds` of real time.
func pump(seconds: float, clients: Array) -> void:
	var started := Time.get_ticks_msec()
	var previous := started
	while Time.get_ticks_msec() - started < seconds * 1000.0:
		var now := Time.get_ticks_msec()
		realtime.poll((now - previous) / 1000.0)
		previous = now
		for client in clients:
			client.poll()
		OS.delay_msec(4)


## Waits until `condition` holds (or `seconds` pass) and reports whether it did.
func until(condition: Callable, clients: Array, seconds := 3.0) -> bool:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < seconds * 1000.0:
		if condition.call():
			return true
		pump(0.02, clients)
	return condition.call()


## Connects, signs in and joins with `character`. Returns the client.
func enter(token: String, character: String) -> Client:
	var client := Client.new(port)
	until(func() -> bool: return client.connected, [client])
	client.send({"ch": "core", "op": "auth", "token": token, "v": RealtimeType.PROTOCOL})
	until(func() -> bool: return not client.last("core", "ready").is_empty(), [client])
	client.send({"ch": "world", "op": "join", "character": character})
	until(func() -> bool: return not client.last("world", "welcome").is_empty(), [client])
	return client


func test_plain_needs_permission() -> void:
	var probe := RealtimeType.new(service.ctx)
	check(probe.start(29999, null, false) and probe.port() == 0, "without TLS and without REALTIME_ALLOW_PLAIN the channel stays off")
	check(probe.start(0, null, true) and probe.port() == 0, "port 0 means off")


func test_endpoint() -> void:
	var token := register("viewer")
	var reply := call_as(token, "GET", "/v1/world/endpoint")
	check(reply.code == 200 and reply.body.available == true and int(reply.body.port) == port and reply.body.secure == false, "endpoint reports the port and that it is unencrypted")
	check(call_as("", "GET", "/v1/world/endpoint").code == 401, "endpoint needs a session")


func test_world() -> void:
	var alice := register("alice")
	var bob := register("bob")
	call_as(alice, "POST", "/v1/characters", {"name": "Aria", "class": "Sorcerer"})
	call_as(bob, "POST", "/v1/characters", {"name": "Bram", "class": "Warrior", "world": "Seasonal"})

	# Sign-in is required and checked.
	var stranger := Client.new(port)
	until(func() -> bool: return stranger.connected, [stranger])
	stranger.send({"ch": "world", "op": "join", "character": "Aria"})
	check(until(func() -> bool: return stranger.disconnected, [stranger]), "a peer that does not sign in first is disconnected")
	var forger := Client.new(port)
	until(func() -> bool: return forger.connected, [forger])
	forger.send({"ch": "core", "op": "auth", "token": "ab".repeat(32), "v": RealtimeType.PROTOCOL})
	check(until(func() -> bool: return forger.disconnected, [forger]), "a made-up token is refused")
	check(str(forger.last("core", "closed").get("reason", "")).contains("expired"), "the refusal says why")
	var silent := Client.new(port)
	until(func() -> bool: return silent.connected, [silent])
	check(until(func() -> bool: return silent.disconnected, [silent], RealtimeType.AUTH_TIMEOUT_SECONDS + 3.0), "a peer that never signs in is dropped after the timeout")

	# Only the account's own characters may join.
	var thief := Client.new(port)
	until(func() -> bool: return thief.connected, [thief])
	thief.send({"ch": "core", "op": "auth", "token": bob, "v": RealtimeType.PROTOCOL})
	until(func() -> bool: return not thief.last("core", "ready").is_empty(), [thief])
	thief.send({"ch": "world", "op": "join", "character": "Aria"})
	check(until(func() -> bool: return not thief.last("core", "refused").is_empty(), [thief]), "joining with someone else's character is refused")
	thief.close()

	# Two players see each other.
	var a := enter(alice, "Aria")
	var welcome_a := a.last("world", "welcome")
	check(welcome_a.get("p") == [0.0, 0.1, 4.0], "a new character starts at the spawn point")
	var b := enter(bob, "Bram")
	var roster: Array = b.last("world", "welcome").get("players", [])
	check(roster.size() == 1 and roster[0].name == "Aria" and roster[0]["class"] == "Sorcerer", "the newcomer is told who is already there")
	check(until(func() -> bool: return a.last("world", "add").get("name") == "Bram", [a, b]), "others are told about the newcomer")
	var a_id := int(welcome_a.id)
	var players: Object = service.ctx.modules.host.services.get_service("world.players")
	var b_id := int(b.last("world", "welcome").get("id", -1))
	check(players.world_of(a_id) == "Eternal" and players.world_of(b_id) == "Seasonal", "the world knows each character's game version")
	check(players.peer_named("bram") == b_id and players.peer_named("Nobody") == -1, "characters in the world can be found by name")

	# Combat rides on the same connection and reads positions from world-network.
	check(service.ctx.modules.host.is_enabled("combat"), "the combat module starts beside world-network")
	var combat_parts := ["combat-classes", "combat-critical", "combat-attack-speed", "combat-progression"]
	check(combat_parts.all(func(id: String) -> bool: return service.ctx.modules.host.is_enabled(id)), "the combat parts load from their folders and start")
	var combat_parent: Object = service.ctx.modules.host.services.get_service("combat.core")
	check(combat_parent != null and combat_parent.parts.size() == 4, "every part plugs into the combat parent")
	a.send({"ch": "combat", "op": "join"})
	check(until(func() -> bool: return a.last("combat", "ready").get("class") == "Sorcerer", [a, b]), "combat ready carries the character's class")
	check(until(func() -> bool: return int(a.last("combat", "snap").get("me", {}).get("max", 0)) == 150, [a, b]), "combat snapshots carry own life")
	a.send({"ch": "combat", "op": "attack", "target": 1})
	check(until(func() -> bool: return a.last("combat", "denied").get("reason") == "safe", [a, b]), "no attacks from the safe city")

	# Legal movement is accepted and shared.
	pump(0.5, [a, b])
	a.send({"ch": "world", "op": "move", "p": [2.0, 0.1, 4.0], "y": 1.0}, false)
	var b_sees_a := func() -> bool:
		for row in b.last("world", "snap").get("players", []):
			if int(row.id) == a_id and row.p == [2.0, 0.1, 4.0]:
				return true
		return false
	check(until(b_sees_a, [a, b]), "the other player sees the move in a snapshot")

	# Impossible movement is rejected and corrected.
	a.inbox.clear()
	a.send({"ch": "world", "op": "move", "p": [300.0, 0.1, 300.0], "y": 0.0}, false)
	check(until(func() -> bool: return a.last("world", "correct").get("p") == [2.0, 0.1, 4.0], [a, b]), "a teleport is corrected back to the last accepted position")
	a.send({"ch": "world", "op": "move", "p": [2.0, 400.0, 4.0], "y": 0.0}, false)
	a.send({"ch": "world", "op": "move", "p": ["x", 0, 0], "y": 0.0}, false)
	a.send({"ch": "world", "op": "move", "p": [1e400, 0, 0]}, false)
	pump(0.3, [a, b])
	var still_there := func() -> bool:
		for row in b.last("world", "snap").get("players", []):
			if int(row.id) == a_id:
				return row.p == [2.0, 0.1, 4.0]
		return false
	check(until(still_there, [a, b]), "after rejected moves the player is still at the last accepted position")

	# Garbage and oversized packets do not hurt the server.
	a.send_raw("not json".to_utf8_buffer())
	a.send_raw(("{\"ch\":\"world\",\"op\":\"move\",\"pad\":\"" + "z".repeat(2000) + "\"}").to_utf8_buffer())
	pump(0.2, [a, b])
	check(not a.disconnected, "a few bad packets are ignored, not fatal")

	# Respawn returns the player to the spawn point.
	a.send({"ch": "world", "op": "respawn"})
	check(until(func() -> bool: return a.last("world", "correct").get("p") == [0.0, 0.1, 4.0], [a, b]), "respawn moves the player to the spawn point")
	pump(0.5, [a, b])
	a.send({"ch": "world", "op": "move", "p": [1.0, 0.1, 5.0], "y": 0.5}, false)
	pump(0.3, [a, b])

	# Leaving saves the location; returning restores it.
	a.close()
	check(until(func() -> bool: return int(b.last("world", "remove").get("id", -1)) == a_id, [b]), "others are told when a player leaves")
	var again := enter(alice, "Aria")
	check(again.last("world", "welcome").get("p") == [1.0, 0.1, 5.0], "a returning character starts where it left")

	# Entering again from another device replaces the older connection.
	var second := enter(alice, "Aria")
	check(until(func() -> bool: return again.disconnected, [again, second, b]), "a second sign-in replaces the first")
	check(str(again.last("core", "closed").get("reason", "")).contains("somewhere else"), "the replaced client is told why")

	# A revoked session is dropped at the next check.
	call_as(alice, "POST", "/v1/auth/logout")
	realtime._housekeeping(Time.get_ticks_msec() / 1000.0 + RealtimeType.RECHECK_SECONDS + 1.0)
	check(until(func() -> bool: return second.disconnected, [second, b]), "signing out disconnects the realtime session")

	# Flooding gets a peer disconnected; everyone else stays.
	for index in RealtimeType.MESSAGES_PER_SECOND * 3 + 10:
		b.send({"ch": "world", "op": "move", "p": [0.0, 0.1, 4.0]}, false)
	check(until(func() -> bool: return b.disconnected, [b]), "a flooding client is disconnected")

	# Switching the module off releases the channel; switching it on again restores it.
	var carol := register("carol")
	call_as(carol, "POST", "/v1/characters", {"name": "Cora", "class": "Archer"})
	var c := enter(carol, "Cora")
	check(not c.last("world", "welcome").is_empty(), "carol is in the world")
	service.ctx.modules.set_enabled("world-network", false)
	c.send({"ch": "world", "op": "move", "p": [0.0, 0.1, 4.0]}, false)
	pump(0.3, [c])
	check(call_as(carol, "GET", "/v1/world/endpoint").code == 404, "the endpoint is gone while the module is off")
	check(not realtime._channels.has("world"), "the channel is released")
	check(service.ctx.modules.host.state_of("combat") == "blocked" and not realtime._channels.has("combat"), "combat stops while world-network is off")
	check(combat_parts.all(func(id: String) -> bool: return service.ctx.modules.host.state_of(id) == "blocked"), "the combat parts stop with their parent")
	service.ctx.modules.set_enabled("world-network", true)
	check(service.ctx.modules.host.is_enabled("combat") and realtime._channels.has("combat"), "combat comes back with world-network")
	combat_parent = service.ctx.modules.host.services.get_service("combat.core")
	check(combat_parts.all(func(id: String) -> bool: return service.ctx.modules.host.is_enabled(id)) and combat_parent.parts.size() == 4, "the parts come back and plug in again")
	c.send({"ch": "world", "op": "join", "character": "Cora"})
	check(until(func() -> bool: return c.inbox.filter(func(m): return m.get("op") == "welcome").size() == 2, [c]), "after re-enabling, the same connection can join again")
	c.close()
	stranger.close()
	forger.close()
	silent.close()
