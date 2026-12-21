extends SceneTree

## Single Player end to end: the LocalWorld node starts the packed server, an account can be
## registered and signed in over HTTP, and the world endpoint reports a realtime port.
## Run tools/build_localworld.py first.

const LocalWorld := preload("res://scripts/local_world.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func call_api(method: int, path: String, payload: Dictionary, token := "") -> Dictionary:
	var request := HTTPRequest.new()
	root.add_child(request)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if token != "":
		headers.append("Authorization: Bearer " + token)
	request.request(LocalWorld.URL + path, headers, method, JSON.stringify(payload) if method == HTTPClient.METHOD_POST else "")
	var reply = await request.request_completed
	request.queue_free()
	var parsed = JSON.parse_string(reply[3].get_string_from_utf8())
	return {"code": reply[1], "body": parsed if parsed is Dictionary else {}}


func _init() -> void:
	if not LocalWorld.available():
		print("FAIL: packed server missing (run tools/build_localworld.py)")
		quit(1)
		return
	var world := LocalWorld.new()
	root.add_child(world)
	await process_frame
	check(world.start() and world.running, "Single Player starts the server")
	check(world.start(), "starting twice is harmless")
	var made = await call_api(HTTPClient.METHOD_POST, "/v1/auth/register", {"username": "solo_%d" % randi_range(1000, 9999), "password": "correct horse battery"})
	check(made.code == 200 or made.code == 201, "an account can be created on the device (status %d)" % made.code)
	var token := str(made.body.get("token", made.body.get("session_token", "")))
	check(token != "", "registering signs the player in")
	var endpoint = await call_api(HTTPClient.METHOD_GET, "/v1/world/endpoint", {}, token)
	check(endpoint.code == 200 and int(endpoint.body.get("port", 0)) == LocalWorld.REALTIME_PORT, "the world endpoint points at the on-device realtime port")
	check(LocalWorld.multiplayer_url(LocalWorld.URL) != LocalWorld.URL, "Multiplayer never keeps the local address")
	check(LocalWorld.multiplayer_url("https://example.org") == LocalWorld.multiplayer_url(), "Multiplayer always uses the game's own server (no address to type)")
	var solo = LocalWorld.account()
	check(solo["username"] == LocalWorld.ACCOUNT_NAME and str(solo["password"]).length() >= 24 and LocalWorld.account()["password"] == solo["password"], "the device account is created once and reused")
	world.stop()
	check(not world.running, "stopping ends the world")
	quit(1 if failures > 0 else 0)
