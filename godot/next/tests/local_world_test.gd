extends SceneTree

## The embedded server (generated into res://localworld by tools/build_localworld.py): it
## boots inside the client project with its own data folder, answers HTTP on the loopback
## address and shuts down cleanly. Run the build script first.

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func _init() -> void:
	var script = load("res://localworld/auth_http.gd") if ResourceLoader.exists("res://localworld/auth_http.gd") else null
	check(script != null, "the embedded server is present (run tools/build_localworld.py)")
	if script == null:
		quit(1)
		return
	var data := OS.get_user_data_dir().path_join("local_world_test")
	OS.set_environment("DATA_DIR", data)
	OS.set_environment("HTTP_PORT", "18765")
	OS.set_environment("REALTIME_PORT", "18766")
	OS.set_environment("REALTIME_ALLOW_PLAIN", "1")
	var server = script.new()
	root.add_child(server)
	check(server.start(), "the embedded server starts")
	var request := HTTPRequest.new()
	root.add_child(request)
	var done := [false, 0, ""]
	request.request_completed.connect(func(_r, code, _h, body): done[0] = true; done[1] = code; done[2] = body.get_string_from_utf8())
	await process_frame
	request.request("http://127.0.0.1:18765/v1/modules")
	var waited := 0
	while not done[0] and waited < 300:
		await process_frame
		waited += 1
	check(done[0] and int(done[1]) > 0, "it answers HTTP on the loopback address (status %s)" % str(done[1]))
	server.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
