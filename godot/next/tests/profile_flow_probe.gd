extends SceneTree

## End-to-end check of profiles and pictures through the real client code against a real
## server. Driven by tools/test_client_account_flow.py. Env: PROBE_URL=http://127.0.0.1:PORT

const ProviderType := preload("res://modules/profile-media/provider.gd")
const RemoteAuthServiceType := preload("res://scripts/remote_auth_service.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)


## Waits for the reply to one specific endpoint; earlier replies are skipped. Gives up
## after `seconds` and records a failure instead of hanging the test run.
func wait_for(service: RemoteAuthService, prefix: String, seconds := 30.0) -> Dictionary:
	var state := {"done": false, "result": {}}
	var handler := func(result: Dictionary) -> void:
		if not state.done and str(result.get("path", "")).begins_with(prefix):
			state.done = true
			state.result = result
	service.completed.connect(handler)
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not state.done and Time.get_ticks_msec() < deadline:
		await process_frame
	service.completed.disconnect(handler)
	if not state.done:
		check(false, "timed out waiting for a reply to " + prefix)
		quit(1)
	return state.result

func new_service(url: String) -> RemoteAuthService:
	var service: RemoteAuthService = RemoteAuthServiceType.new()
	service.remember_device = false
	root.add_child(service)
	service.session_token = ""
	service.api_url = url
	return service


func make_photo(path: String, width: int, height: int) -> void:
	var image := Image.create(width, height, false, Image.FORMAT_RGB8)
	for x in width:
		for y in height:
			image.set_pixel(x, y, Color(float(x) / width, float(y) / height, 0.5))
	image.save_png(path)


func run() -> void:
	var url := OS.get_environment("PROBE_URL")
	var suffix := str(randi() % 1000000)
	var alice := new_service(url)
	alice.request_register("pa_" + suffix, "Probe-password-123")
	var registered := await wait_for(alice, "/v1/auth/register")
	var alice_id := str(registered.account.get("user_id", ""))
	var bob := new_service(url)
	bob.request_register("pb_" + suffix, "Probe-password-123")
	await wait_for(bob, "/v1/auth/register")

	# Profile editing is validated by the server and the message reaches the client.
	alice.update_profile({"display_name": "Alice", "status": "Online", "bio": "x".repeat(600)})
	var too_long := await wait_for(alice, "/v1/profile")
	check(not too_long.ok and str(too_long.message).contains("500"), "an over-long bio is refused with the server's reason")
	alice.update_profile({"display_name": "Alice", "status": "Exploring", "bio": "Hello there", "privacy": "public"})
	var saved := await wait_for(alice, "/v1/profile")
	check(saved.ok and saved.profile.display_name == "Alice" and saved.profile.privacy == "public", "a valid profile is saved")

	# A phone-sized photo is shrunk on the device, uploaded and shown back.
	var photo_path := "user://probe_photo.png"
	make_photo(photo_path, 2400, 1600)
	var pictures = ProviderType.new()
	pictures.configure({"account": {"username": "pa_" + suffix}, "transport": alice})
	pictures.upload_file(photo_path, "avatar")
	await wait_for(alice, "/v1/media/profile")
	await wait_for(alice, "/v1/media/profile?")
	var avatar: Texture2D = pictures.texture("pa_" + suffix, "avatar")
	check(avatar != null and avatar.get_size() == Vector2(256, 256), "the uploaded portrait comes back as a 256x256 texture")
	pictures.upload_file(photo_path, "cover")
	await wait_for(alice, "/v1/media/profile")
	await wait_for(alice, "/v1/media/profile?")
	var cover: Texture2D = pictures.texture("pa_" + suffix, "cover")
	check(cover != null and cover.get_size() == Vector2(1200, 400), "the uploaded cover comes back as a 1200x400 texture")
	check(pictures.prepare(Image.load_from_file(photo_path), "avatar").size() < 512 * 1024, "the client shrinks photos well under the upload limit")

	# Another player sees it while the profile is public, and not once it is private.
	var bob_pictures = ProviderType.new()
	bob_pictures.configure({"account": {"username": "pb_" + suffix}, "transport": bob})
	bob_pictures.request("pa_" + suffix, "avatar")
	await wait_for(bob, "/v1/media/profile")
	check(bob_pictures.texture("pa_" + suffix, "avatar") != null, "a public portrait is visible to another player")
	alice.update_profile({"privacy": "private"})
	await wait_for(alice, "/v1/profile")
	bob.load_public_profile(alice_id)
	var hidden := await wait_for(bob, "/v1/profile?")
	check(not hidden.ok and int(hidden.get("status", 0)) == 403 and str(hidden.message).contains("private"), "a private profile is refused to others with a clear reason")
	var other_pictures = ProviderType.new()
	other_pictures.configure({"account": {"username": "pb_" + suffix}, "transport": bob})
	other_pictures.request("pa_" + suffix, "cover")
	var refused := await wait_for(bob, "/v1/media/profile")
	check(not refused.ok and int(refused.get("status", 0)) == 403 and other_pictures.texture("pa_" + suffix, "cover") == null, "a private cover is refused to others")

	pictures.remove("avatar")
	await wait_for(alice, "/v1/media/remove")
	check(pictures.texture("pa_" + suffix, "avatar") == null, "removing a picture clears it on the client")

	quit(0 if failures == 0 else 1)
