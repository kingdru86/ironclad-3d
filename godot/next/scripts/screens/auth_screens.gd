extends "res://scripts/screens/screen_base.gd"
## Login, registration, recovery codes, password recovery and the security screen.

const AccountSecurityViewType = preload("res://scripts/account_security_view.gd")


func show_login():
	screen = ScreenIds.Screen.LOGIN
	clear_ui()
	var root = CenterContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)
	add_version_label()
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(480, 530)
	panel.add_theme_stylebox_override("panel", panel_style(appearance.color_for("#0d2437ee"), appearance.color_for("#d9a957")))
	root.add_child(panel)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	add_title("IRONCLAD ACCOUNT", 25, appearance.color_for("#ffe2a0"))
	add_title("Independent login • session protected", 13, appearance.color_for("#75e5d5"))
	var notice_text := login_notice
	login_notice = ""
	var server_url = add_field("Server URL (PC LAN address)", false, remote_auth.api_url, 38)
	var user = add_field("Username", false, auth.get_remembered_username(), 42)
	var passcode = add_field("Password", true, "", 42)
	var login_options = HBoxContainer.new()
	login_options.add_theme_constant_override("separation", 12)
	content.add_child(login_options)
	var remember_username = CheckBox.new()
	remember_username.text = "Remember username"
	remember_username.button_pressed = not auth.get_remembered_username().is_empty()
	login_options.add_child(remember_username)
	var remember_device = CheckBox.new()
	remember_device.text = "Remember this device"
	remember_device.button_pressed = remote_auth.remember_device
	login_options.add_child(remember_device)
	var message = Label.new()
	message.text = notice_text
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_color_override("font_color", appearance.color_for("#ffcf88"))
	content.add_child(message)
	var sign_in = Button.new()
	sign_in.text = "SIGN IN"
	sign_in.custom_minimum_size.y = 44
	sign_in.pressed.connect(attempt_login.bind(server_url, user, passcode, remember_username, remember_device, message))
	content.add_child(sign_in)
	var quick_unlock = Button.new()
	quick_unlock.text = "USE BIOMETRIC / DEVICE UNLOCK"
	quick_unlock.custom_minimum_size.y = 42
	quick_unlock.disabled = remote_auth.session_token.is_empty()
	quick_unlock.pressed.connect(func(): device_unlock(message))
	content.add_child(quick_unlock)
	var unlock_hint = Label.new()
	unlock_hint.text = "Passwords are never stored. Device unlock resumes your saved server session; native biometrics need a plugin that is not in this build."
	unlock_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	unlock_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	unlock_hint.add_theme_font_size_override("font_size", 11)
	unlock_hint.add_theme_color_override("font_color", appearance.color_for("#9eb6c0"))
	content.add_child(unlock_hint)
	var links = HBoxContainer.new()
	links.alignment = BoxContainer.ALIGNMENT_CENTER
	links.add_theme_constant_override("separation", 28)
	content.add_child(links)
	var register_button = Button.new()
	register_button.text = "REGISTER"
	register_button.set_meta("style", "link")
	register_button.pressed.connect(func():
		show_register(server_url.text.strip_edges().rstrip("/"), remember_device.button_pressed)
	)
	links.add_child(register_button)
	var forgot_button = Button.new()
	forgot_button.text = "FORGOT PASSWORD"
	forgot_button.set_meta("style", "link")
	forgot_button.pressed.connect(show_reset_password)
	links.add_child(forgot_button)
	add_button("BACK", app.show_title)


func show_register(address: String = "", remember: bool = true):
	clear_ui()
	var root = CenterContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(480, 390)
	panel.add_theme_stylebox_override("panel", panel_style(appearance.color_for("#0d2437ee"), appearance.color_for("#d9a957")))
	root.add_child(panel)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	add_title("CREATE IRONCLAD ACCOUNT", 23, appearance.color_for("#ffe2a0"))
	var server = add_field("Server URL", false, address if address != "" else remote_auth.api_url, 38)
	var user = add_field("Username", false, "", 42)
	var passcode = add_field("Password (8+ characters)", true, "", 42)
	var confirm = add_field("Confirm password", true, "", 42)
	var message = Label.new()
	message.text = "Username: 3-24 letters, numbers or underscores • Password: 8+ characters"
	message.custom_minimum_size.y = 34
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_font_size_override("font_size", 12)
	message.add_theme_color_override("font_color", appearance.color_for("#ffcf88"))
	content.add_child(message)
	var create = Button.new()
	create.text = "CREATE ACCOUNT"
	create.custom_minimum_size.y = 52
	create.focus_mode = Control.FOCUS_ALL
	create.pressed.connect(func():
		var target: String = server.text.strip_edges().rstrip("/")
		if not (target.begins_with("https://") or target.begins_with("http://")):
			message.text = "Enter the server address including https:// or http://."
			return
		if target != remote_auth.api_url and (not remote_auth.session_token.is_empty() or not remote_auth.queued_requests.is_empty()):
			message.text = "Finish connecting or sign out before switching servers."
			return
		remote_auth.api_url = target
		remote_auth.remember_device = remember
		attempt_register(user, passcode, confirm, message)
	)
	content.add_child(create)
	add_button("BACK TO SIGN IN", show_login)


func attempt_register(user:LineEdit, passcode:LineEdit, confirm:LineEdit, message:Label):
	if user.text.strip_edges().length()<3:
		message.text = "Username must be at least 3 characters."
		return
	if passcode.text.length()<8:
		message.text = "Password must be at least 8 characters."
		return
	if passcode.text != confirm.text:
		message.text = "Passwords do not match."
		return
	pending_auth_mode = "register"
	pending_auth_message = message
	message.text = "Creating account on server…"
	remote_auth.request_register(user.text, passcode.text)


func attempt_login(server_url:LineEdit, user:LineEdit, passcode:LineEdit, remember_username:CheckBox, remember_device:CheckBox, message:Label):
	remote_auth.api_url = server_url.text.strip_edges().rstrip("/")
	remote_auth.remember_device = remember_device.button_pressed
	auth.remember(user.text if remember_username.button_pressed else "", remember_device.button_pressed)
	pending_auth_mode = "login"
	pending_auth_message = message
	message.text = "Connecting to account server…"
	if remote_auth.is_insecure_transport():
		message.text = "Warning: this server uses plain HTTP over the internet, so your password can be intercepted. Ask the host to enable HTTPS.\n" + message.text
	remote_auth.request_login(user.text, passcode.text)


func show_reset_password():
	begin_card(Vector2(480, 500))
	add_title("RECOVER ACCOUNT", 25, appearance.color_for("#ffe2a0"))
	add_title("Use one of the recovery codes you saved when you registered. Each code works once.", 14, appearance.color_for("#c6d5dc"))
	var server_url = add_field("Server URL", false, remote_auth.api_url, 38)
	var user = add_field("Username", false, auth.get_remembered_username())
	var code = add_field("Recovery code (XXXX-XXXX-XXXX-XXXX)")
	var fresh = add_field("New password (8+ characters)", true)
	var confirm = add_field("Confirm new password", true)
	var message = add_message_label()
	var reset = Button.new()
	reset.text = "RESET PASSWORD"
	reset.custom_minimum_size.y = 44
	reset.pressed.connect(attempt_recovery.bind(server_url, user, code, fresh, confirm, message))
	content.add_child(reset)
	add_button("BACK TO SIGN IN", show_login)


func attempt_recovery(server_url:LineEdit, user:LineEdit, code:LineEdit, fresh:LineEdit, confirm:LineEdit, message:Label):
	if fresh.text.length()<8:
		message.text = "New password must be at least 8 characters."
		return
	if fresh.text != confirm.text:
		message.text = "Passwords do not match."
		return
	remote_auth.api_url = server_url.text.strip_edges().rstrip("/")
	pending_auth_message = message
	message.text = "Checking recovery code…"
	remote_auth.request_recover(user.text, code.text, fresh.text)


func show_recovery_codes(codes: Array):
	screen = ScreenIds.Screen.HOME
	begin_card(Vector2(480, 460))
	add_title("SAVE YOUR RECOVERY CODES", 23, appearance.color_for("#ffe2a0"))
	add_title("These are the only way back into your account if you forget your password. They are shown once. Each works one time.", 14, appearance.color_for("#c6d5dc"))
	var list = Label.new()
	list.text = "\n".join(codes)
	list.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_theme_font_size_override("font_size", 19)
	list.add_theme_color_override("font_color", Color("#f2f5f3"))
	content.add_child(list)
	add_button("COPY ALL CODES", func(): DisplayServer.clipboard_set("\n".join(codes)))
	var saved = CheckBox.new()
	saved.text = "I have saved these codes somewhere safe"
	content.add_child(saved)
	var continue_button = Button.new()
	continue_button.text = "CONTINUE"
	continue_button.custom_minimum_size.y = 46
	continue_button.disabled = true
	content.add_child(continue_button)
	saved.toggled.connect(func(checked): continue_button.disabled = not checked)
	continue_button.pressed.connect(finish_registration)


func finish_registration():
	app.show_home()
	remote_auth.load_profile()
	remote_auth.list_friends()
	remote_auth.list_characters()


func show_security():
	var center = app.social_page("SECURITY")
	content = center
	content.add_theme_constant_override("separation", 10)
	var view = AccountSecurityViewType.new()
	view.transport = remote_auth
	view.accent = appearance.accent()
	view.muted = appearance.color_for("#c6d5dc")
	view.warning = appearance.color_for("#ffcf88")
	content.add_child(view)
	add_button("BACK TO SETTINGS", app.show_settings)


## Resumes the saved SERVER session. A local file alone never signs anyone in.
func device_unlock(message:Label):
	if remote_auth.session_token.is_empty():
		message.text = "No saved session on this device. Sign in with your password."
		return
	if auth.biometric_available():
		var verified = auth.biometric_login()
		if not verified.ok and verified.message.contains("not completed"):
			message.text = verified.message
			return
	pending_auth_message = message
	message.text = "Resuming your saved session…"
	remote_auth.restore_session()
