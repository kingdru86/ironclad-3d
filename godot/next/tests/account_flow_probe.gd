extends SceneTree

## End-to-end check of the client account flow against a real server.
## Driven by tools/test_client_account_flow.py (not a *_test.gd, so the plain
## suite skips it). Env: PROBE_URL=http://127.0.0.1:PORT

const AccountSecurityViewType := preload("res://scripts/account_security_view.gd")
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


func run() -> void:
	var url := OS.get_environment("PROBE_URL")
	var phone := new_service(url)

	# Plain HTTP is only acceptable on this device or a private network.
	var cases := {
		"http://127.0.0.1:8080": false, "http://localhost:8080": false,
		"http://192.168.1.20:8080": false, "http://10.0.0.5": false,
		"http://172.20.0.2": false, "http://172.32.0.2": true,
		"http://203.0.113.9:8080": true, "https://example.com": false,
	}
	var original := phone.api_url
	for address in cases:
		phone.api_url = address
		check(phone.is_insecure_transport() == cases[address], "insecure-transport check for %s" % address)
	phone.api_url = original

	# Register: a session and 8 recovery codes come back together.
	var username := "probe_%d" % (randi() % 1000000)
	phone.request_register(username, "Probe-password-123")
	var registered := await wait_for(phone, "/v1/auth/register")
	check(registered.get("ok", false) and registered.get("recovery_codes", []).size() == 8, "registration returns a session and 8 recovery codes")
	check(phone.session_token.length() == 64, "client holds the session token")

	# The security view lists this device.
	var view: AccountSecurityView = AccountSecurityViewType.new()
	view.transport = phone
	root.add_child(view)
	await wait_for(phone, "/v1/auth/sessions")
	check(view._devices.get_child_count() == 1, "security view shows one signed-in device")

	# A wrong current password must be refused WITHOUT signing the user out.
	view._current_password.text = "not-my-password"
	view._new_password.text = "Fresh-password-456"
	view._confirm_password.text = "Fresh-password-456"
	view._change_password()
	var refused := await wait_for(phone, "/v1/auth/password")
	check(not refused.get("ok", true) and phone.session_token.length() == 64, "wrong current password is refused and the session stays signed in")

	# Mismatched confirmation never reaches the server.
	view._current_password.text = "Probe-password-123"
	view._confirm_password.text = "something-else-1"
	view._change_password()
	check(view._status.text.contains("do not match"), "mismatched confirmation is caught on the client")

	# A real password change.
	view._confirm_password.text = "Fresh-password-456"
	view._change_password()
	var changed := await wait_for(phone, "/v1/auth/password")
	check(changed.get("ok", false), "password change succeeds")
	await wait_for(phone, "/v1/auth/sessions")

	# Second device signs in with the new password.
	var laptop := new_service(url)
	laptop.request_login(username, "Fresh-password-456")
	var laptop_login := await wait_for(laptop, "/v1/auth/login")
	check(laptop_login.get("ok", false), "second device signs in with the new password")
	phone.list_sessions()
	await wait_for(phone, "/v1/auth/sessions")
	check(view._devices.get_child_count() == 2, "security view now shows two devices")

	# Signing out other devices ends the laptop's session, and the laptop notices.
	view._sign_out_others()
	await wait_for(phone, "/v1/auth/logout_all")
	await wait_for(phone, "/v1/auth/sessions")
	check(view._devices.get_child_count() == 1, "other devices were signed out")
	laptop.restore_session()
	await wait_for(laptop, "/v1/auth/session")
	check(laptop.session_token == "", "signed-out device drops its token")

	# New recovery codes replace the old ones.
	var old_code: String = registered.recovery_codes[0]
	view._codes_password.text = "Fresh-password-456"
	view._regenerate_codes()
	await wait_for(phone, "/v1/auth/recovery/regenerate")
	check(view._last_codes.size() == 8 and view._copy_codes.visible, "new recovery codes are shown with a copy button")
	var fresh_code: String = view._last_codes[0]

	# Recovery works once, and old codes are dead.
	var stranger := new_service(url)
	stranger.request_recover(username, old_code, "Recovered-pass-789")
	var stale := await wait_for(stranger, "/v1/auth/recover")
	check(not stale.get("ok", true), "a replaced recovery code is rejected")
	stranger.request_recover(username, fresh_code, "Recovered-pass-789")
	var recovered := await wait_for(stranger, "/v1/auth/recover")
	check(recovered.get("ok", false) and int(recovered.get("recovery_codes_remaining", 0)) == 7, "recovery code resets the password")
	stranger.request_recover(username, fresh_code, "Another-pass-000")
	var reused := await wait_for(stranger, "/v1/auth/recover")
	check(not reused.get("ok", true), "a recovery code cannot be used twice")

	phone.list_sessions()
	var after_recovery := await wait_for(phone, "/v1/auth/sessions")
	check(not after_recovery.get("ok", true) and phone.session_token == "", "recovery signs out every device, including the original")

	quit(0 if failures == 0 else 1)
