extends SceneTree

# Live check of the client side of the shared world against a running server (not a
# *_test.gd, so the plain suite skips it). Uses the game's own code: remote_auth_service
# to register and create a character, GET /v1/world/endpoint, then WorldLink (DTLS when
# the server reports it) to sign in, join, move, and be corrected after a teleport.
# Env: WORLD_PROBE_URL=https://localhost:PORT  WORLD_PROBE_CA=/path/ca.pem (optional)
# Exit 0 when every step worked; prints each step.

const WorldLink := preload("res://modules/world-network/world_link.gd")


func _initialize():
	call_deferred("run")


func run():
	var service = load("res://scripts/remote_auth_service.gd").new()
	root.add_child(service)
	service.api_url = OS.get_environment("WORLD_PROBE_URL")
	var ca := OS.get_environment("WORLD_PROBE_CA")
	if ca != "":
		ProjectSettings.set_setting("ironclad/tls_ca_path", ca)
	service.request_register("probe_%d" % (randi() % 100000), "Probe-password-123")
	var registered: Dictionary = await service.completed
	step("registered", registered.get("ok", false))
	service.create_character("Probe", "Warrior")
	step("character created", (await service.completed).get("ok", false))
	service.request_json("/v1/world/endpoint", {}, true, HTTPClient.METHOD_GET)
	var endpoint: Dictionary = await service.completed
	step("endpoint available (secure=%s, port=%s)" % [endpoint.get("secure"), endpoint.get("port")], endpoint.get("available", false))

	var tls: TLSOptions = null
	if endpoint.get("secure", false):
		var authority := X509Certificate.new()
		tls = TLSOptions.client(authority) if ca != "" and authority.load(ca) == OK else TLSOptions.client()
	var host: String = service.api_url.get_slice("://", 1).get_slice("/", 0).get_slice(":", 0)
	var link := WorldLink.new()
	link.open(IP.resolve_hostname(host), host, int(endpoint.get("port", 0)), service.session_token, tls)
	var welcome := await wait_for(link, "welcome", func(): link.send("world", {"op": "join", "character": "Probe"}))
	step("signed in over %s and joined at %s" % ["DTLS" if tls != null else "plain UDP", welcome.get("p")], not welcome.is_empty())
	link.send("world", {"op": "move", "p": [500.0, 0.1, 500.0], "y": 0.0}, false)
	var correction := await wait_for(link, "correct")
	step("teleport corrected back to %s" % [correction.get("p")], correction.get("p") == welcome.get("p"))
	link.close()
	quit(0 if failed == 0 else 3)


var failed := 0
var _join_sent := false


func step(label: String, ok: bool) -> void:
	print(("OK    " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


## Polls the link until a world message with `op` arrives (or 10 s pass). `on_ready`
## runs once when the link has signed in.
func wait_for(link, op: String, on_ready := Callable()) -> Dictionary:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 10000:
		for message in link.poll():
			if message.get("op") == op:
				return message
		if link.state == "ready" and on_ready.is_valid() and not _join_sent:
			_join_sent = true
			on_ready.call()
		if link.state == "closed":
			print("closed: ", link.close_reason)
			return {}
		await process_frame
	return {}
