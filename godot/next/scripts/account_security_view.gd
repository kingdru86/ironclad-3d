class_name AccountSecurityView
extends VBoxContainer

## Core account security screen: change password, recovery codes and the list of
## signed-in devices. It talks only to RemoteAuthService, so it works with any
## theme and has no knowledge of the social modules.

var transport
var accent := Color("#ffe2a0")
var muted := Color("#c6d5dc")
var warning := Color("#ffcf88")

var status:Label
var current_password:LineEdit
var new_password:LineEdit
var confirm_password:LineEdit
var codes_password:LineEdit
var codes_remaining:Label
var codes_output:Label
var copy_codes:Button
var devices:VBoxContainer
var _last_codes:Array=[]

func _ready():
	add_theme_constant_override("separation",10)
	_heading("ACCOUNT & SECURITY",26,accent)
	status=Label.new(); status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; status.add_theme_color_override("font_color",warning); add_child(status)

	_heading("Change password",18,accent)
	current_password=_secret("Current password")
	new_password=_secret("New password (8+ characters)")
	confirm_password=_secret("Confirm new password")
	var change:=Button.new(); change.text="CHANGE PASSWORD"; change.custom_minimum_size.y=42; change.pressed.connect(_change_password); add_child(change)
	_note("Changing your password signs out every other device.")

	_heading("Recovery codes",18,accent)
	codes_remaining=Label.new(); codes_remaining.add_theme_color_override("font_color",muted); add_child(codes_remaining)
	_note("Recovery codes are the only way back into your account if you forget your password. Each works once.")
	codes_password=_secret("Password (to generate new codes)")
	var regenerate:=Button.new(); regenerate.text="GENERATE NEW CODES"; regenerate.custom_minimum_size.y=42; regenerate.pressed.connect(_regenerate); add_child(regenerate)
	codes_output=Label.new(); codes_output.add_theme_color_override("font_color",Color("#f2f5f3")); codes_output.add_theme_font_size_override("font_size",17); add_child(codes_output)
	copy_codes=Button.new(); copy_codes.text="COPY CODES"; copy_codes.visible=false; copy_codes.pressed.connect(func(): DisplayServer.clipboard_set("\n".join(_last_codes)); status.text="Codes copied. Store them somewhere safe."); add_child(copy_codes)

	_heading("Signed-in devices",18,accent)
	devices=VBoxContainer.new(); devices.add_theme_constant_override("separation",8); add_child(devices)
	var others:=Button.new(); others.text="SIGN OUT ALL OTHER DEVICES"; others.custom_minimum_size.y=42; others.pressed.connect(func(): status.text="Signing out other devices…"; transport.sign_out_other_devices()); add_child(others)

	transport.completed.connect(_on_result)
	_refresh_remaining()
	transport.list_sessions()

func _exit_tree():
	if transport!=null and is_instance_valid(transport) and transport.completed.is_connected(_on_result): transport.completed.disconnect(_on_result)

func _heading(text:String, size:int, color:Color):
	var label:=Label.new(); label.text=text; label.add_theme_font_size_override("font_size",size); label.add_theme_color_override("font_color",color); add_child(label)

func _note(text:String):
	var label:=Label.new(); label.text=text; label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; label.add_theme_font_size_override("font_size",12); label.add_theme_color_override("font_color",muted); add_child(label)

func _secret(placeholder:String) -> LineEdit:
	var field:=LineEdit.new(); field.placeholder_text=placeholder; field.secret=true; field.custom_minimum_size.y=40; add_child(field); return field

func _refresh_remaining():
	var count:=int(transport.account.get("recovery_codes_remaining",0))
	codes_remaining.text="%d recovery code%s remaining" % [count,"" if count==1 else "s"]
	if count==0: codes_remaining.text+="  •  generate new codes now"

func _change_password():
	if new_password.text.length()<8: status.text="New password must be at least 8 characters."; return
	if new_password.text!=confirm_password.text: status.text="New passwords do not match."; return
	status.text="Changing password…"
	transport.change_password(current_password.text,new_password.text)

func _regenerate():
	if codes_password.text.is_empty(): status.text="Enter your password to generate new codes."; return
	status.text="Generating new recovery codes…"
	transport.regenerate_recovery_codes(codes_password.text)

func _on_result(result:Dictionary):
	var path:=str(result.get("path",""))
	if not path.begins_with("/v1/auth/"): return
	if not result.get("ok",false):
		status.text=str(result.get("message","Request failed."))
		return
	match path:
		"/v1/auth/sessions": _show_devices(result.get("sessions",[]))
		"/v1/auth/password":
			status.text="Password changed. Other devices were signed out."
			current_password.text=""; new_password.text=""; confirm_password.text=""
			transport.list_sessions()
		"/v1/auth/recovery/regenerate":
			_last_codes=result.get("recovery_codes",[])
			transport.account["recovery_codes_remaining"]=_last_codes.size()
			codes_output.text="\n".join(_last_codes); copy_codes.visible=true; codes_password.text=""
			status.text="New codes generated. The old ones no longer work. Save these now; they are shown only once."
			_refresh_remaining()
		"/v1/auth/sessions/revoke", "/v1/auth/logout_all":
			status.text="Device signed out." if path.ends_with("revoke") else "Other devices signed out."
			transport.list_sessions()

func _show_devices(rows:Array):
	for child in devices.get_children(): child.queue_free()
	for row in rows:
		var line:=HBoxContainer.new(); line.add_theme_constant_override("separation",10)
		var label:=Label.new(); label.size_flags_horizontal=Control.SIZE_EXPAND_FILL; label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		var seen:=Time.get_datetime_string_from_unix_time(int(row.get("last_seen",0))).replace("T"," ")
		label.text="%s%s\nSigned in %s" % [str(row.get("device","Unknown device")),"  (this device)" if row.get("current",false) else "",seen]
		label.add_theme_color_override("font_color",Color("#f2f5f3") if row.get("current",false) else muted)
		line.add_child(label)
		if not row.get("current",false):
			var out:=Button.new(); out.text="SIGN OUT"; out.custom_minimum_size=Vector2(96,40)
			var identifier:=str(row.get("id",""))
			out.pressed.connect(func(): status.text="Signing out device…"; transport.revoke_session(identifier))
			line.add_child(out)
		devices.add_child(line)
