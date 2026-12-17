class_name AccountSecurityView
extends VBoxContainer

## Core account security screen: change password, recovery codes and the list of
## signed-in devices. It talks only to RemoteAuthService, so it works with any
## theme and has no knowledge of the social modules.

const MIN_PASSWORD_LENGTH := 8
const ROW_HEIGHT := 42

var transport: RemoteAuthService
var accent := Color("#ffe2a0")
var muted := Color("#c6d5dc")
var warning := Color("#ffcf88")

var _status: Label
var _current_password: LineEdit
var _new_password: LineEdit
var _confirm_password: LineEdit
var _codes_password: LineEdit
var _codes_remaining: Label
var _codes_output: Label
var _copy_codes: Button
var _devices: VBoxContainer
var _last_codes: Array = []


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_build_header()
	_build_password_section()
	_build_recovery_section()
	_build_devices_section()
	transport.completed.connect(_on_result)
	_refresh_remaining()
	transport.list_sessions()


func _exit_tree() -> void:
	if is_instance_valid(transport) and transport.completed.is_connected(_on_result):
		transport.completed.disconnect(_on_result)


# --- layout ---------------------------------------------------------------

func _build_header() -> void:
	_add_heading("ACCOUNT & SECURITY", 26)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", warning)
	add_child(_status)


func _build_password_section() -> void:
	_add_heading("Change password", 18)
	_current_password = _add_secret_field("Current password")
	_new_password = _add_secret_field("New password (%d+ characters)" % MIN_PASSWORD_LENGTH)
	_confirm_password = _add_secret_field("Confirm new password")
	_add_action("CHANGE PASSWORD", _change_password)
	_add_note("Changing your password signs out every other device.")


func _build_recovery_section() -> void:
	_add_heading("Recovery codes", 18)
	_codes_remaining = Label.new()
	_codes_remaining.add_theme_color_override("font_color", muted)
	add_child(_codes_remaining)
	_add_note("Recovery codes are the only way back into your account if you forget your password. Each works once.")
	_codes_password = _add_secret_field("Password (to generate new codes)")
	_add_action("GENERATE NEW CODES", _regenerate_codes)
	_codes_output = Label.new()
	_codes_output.add_theme_color_override("font_color", Color("#f2f5f3"))
	_codes_output.add_theme_font_size_override("font_size", 17)
	add_child(_codes_output)
	_copy_codes = _add_action("COPY CODES", _copy_codes_to_clipboard)
	_copy_codes.visible = false


func _build_devices_section() -> void:
	_add_heading("Signed-in devices", 18)
	_devices = VBoxContainer.new()
	_devices.add_theme_constant_override("separation", 8)
	add_child(_devices)
	_add_action("SIGN OUT ALL OTHER DEVICES", _sign_out_others)


func _add_heading(text: String, size: int) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", accent)
	add_child(label)


func _add_note(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", muted)
	add_child(label)


func _add_secret_field(placeholder: String) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	field.secret = true
	field.custom_minimum_size.y = 40
	add_child(field)
	return field


func _add_action(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = ROW_HEIGHT
	button.pressed.connect(callback)
	add_child(button)
	return button


# --- actions --------------------------------------------------------------

func _change_password() -> void:
	if _new_password.text.length() < MIN_PASSWORD_LENGTH:
		_status.text = "New password must be at least %d characters." % MIN_PASSWORD_LENGTH
		return
	if _new_password.text != _confirm_password.text:
		_status.text = "New passwords do not match."
		return
	_status.text = "Changing password…"
	transport.change_password(_current_password.text, _new_password.text)


func _regenerate_codes() -> void:
	if _codes_password.text.is_empty():
		_status.text = "Enter your password to generate new codes."
		return
	_status.text = "Generating new recovery codes…"
	transport.regenerate_recovery_codes(_codes_password.text)


func _copy_codes_to_clipboard() -> void:
	DisplayServer.clipboard_set("\n".join(_last_codes))
	_status.text = "Codes copied. Store them somewhere safe."


func _sign_out_others() -> void:
	_status.text = "Signing out other devices…"
	transport.sign_out_other_devices()


func _sign_out_device(session_id: String) -> void:
	_status.text = "Signing out device…"
	transport.revoke_session(session_id)


# --- responses ------------------------------------------------------------

func _on_result(result: Dictionary) -> void:
	var path := str(result.get("path", ""))
	if not path.begins_with("/v1/auth/"):
		return
	if not result.get("ok", false):
		_status.text = str(result.get("message", "Request failed."))
		return
	match path:
		"/v1/auth/sessions":
			_show_devices(result.get("sessions", []))
		"/v1/auth/password":
			_status.text = "Password changed. Other devices were signed out."
			_clear_password_fields()
			transport.list_sessions()
		"/v1/auth/recovery/regenerate":
			_show_new_codes(result.get("recovery_codes", []))
		"/v1/auth/sessions/revoke":
			_status.text = "Device signed out."
			transport.list_sessions()
		"/v1/auth/logout_all":
			_status.text = "Other devices signed out."
			transport.list_sessions()


func _clear_password_fields() -> void:
	_current_password.text = ""
	_new_password.text = ""
	_confirm_password.text = ""


func _show_new_codes(codes: Array) -> void:
	_last_codes = codes
	transport.account["recovery_codes_remaining"] = codes.size()
	_codes_output.text = "\n".join(codes)
	_copy_codes.visible = true
	_codes_password.text = ""
	_status.text = "New codes generated. The old ones no longer work. Save these now; they are shown only once."
	_refresh_remaining()


func _refresh_remaining() -> void:
	var count := int(transport.account.get("recovery_codes_remaining", 0))
	_codes_remaining.text = "%d recovery code%s remaining" % [count, "" if count == 1 else "s"]
	if count == 0:
		_codes_remaining.text += "  •  generate new codes now"


func _show_devices(rows: Array) -> void:
	for child in _devices.get_children():
		# Detach first: queue_free alone keeps the old rows in the list until the next frame.
		_devices.remove_child(child)
		child.queue_free()
	for row in rows:
		_devices.add_child(_device_row(row))


func _device_row(row: Dictionary) -> HBoxContainer:
	var is_current := bool(row.get("current", false))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	var label := Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var seen := Time.get_datetime_string_from_unix_time(int(row.get("last_seen", 0))).replace("T", " ")
	var device := str(row.get("device", "Unknown device"))
	label.text = "%s%s\nSigned in %s" % [device, "  (this device)" if is_current else "", seen]
	label.add_theme_color_override("font_color", Color("#f2f5f3") if is_current else muted)
	line.add_child(label)
	if not is_current:
		var sign_out := Button.new()
		sign_out.text = "SIGN OUT"
		sign_out.custom_minimum_size = Vector2(96, 40)
		sign_out.pressed.connect(_sign_out_device.bind(str(row.get("id", ""))))
		line.add_child(sign_out)
	return line
