class_name AuthService
extends RefCounted
## Legacy on-device accounts. Switched off (local_accounts_enabled is false): accounts live on the
## server, and Single Player signs in to its own local world server.

signal auth_changed(account)

const STORE_PATH := "user://ironclad_accounts.json"
const SESSION_PATH := "user://ironclad_session.json"
const PREFS_PATH := "user://ironclad_login_preferences.json"
const USER_ID_START_SUFFIX := 101
const USER_ID_PREFIX_COUNT := 10000
var account: Dictionary = {}
var session_token := ""
var remembered_username := ""
var device_unlock_enabled := false
## The on-device account store below keeps unsalted hashes and predictable tokens.
## It exists only as a development/test fixture and can never sign anyone in
## unless a test explicitly enables it; real sign-in is server-side (RemoteAuthService).
var local_accounts_enabled := false

func _init():
	_load_preferences()
	restore_session()

func register(username:String, password:String) -> Dictionary:
	if not local_accounts_enabled: return {"ok":false,"message":"Local accounts are disabled. Create your account on the server."}
	username=username.strip_edges()
	if username.length() < 3 or password.length() < 6:
		return {"ok":false,"message":"Use a username of 3+ characters and password of 6+ characters."}
	var accounts=_read_accounts()
	if accounts.has(username.to_lower()):
		return {"ok":false,"message":"That username is already registered."}
	accounts[username.to_lower()]={"username":username,"user_id":_generate_user_id(accounts),"password_hash":password.sha256_text(),"created_at":Time.get_unix_time_from_system()}
	if not _write_json(STORE_PATH,accounts):
		return {"ok":false,"message":"Unable to save account data on this device."}
	return login(username,password)

func login(username:String, password:String, remember_username:bool=false, remember_device:bool=false) -> Dictionary:
	if not local_accounts_enabled: return {"ok":false,"message":"Local sign-in is disabled. Sign in with the server."}
	var accounts=_read_accounts()
	var key=username.strip_edges().to_lower()
	if not accounts.has(key) or accounts[key].get("password_hash","") != password.sha256_text():
		return {"ok":false,"message":"Invalid username or password."}
	account=accounts[key]
	session_token= "%s-%s" % [str(Time.get_unix_time_from_system()),str(randi())]
	if not _write_json(SESSION_PATH,{"token":session_token,"username":account.username,"expires_at":Time.get_unix_time_from_system()+2592000}):
		account={}
		session_token=""
		return {"ok":false,"message":"Unable to save the login session on this device."}
	remembered_username=username if remember_username else ""
	device_unlock_enabled=remember_device
	_save_preferences()
	auth_changed.emit(account)
	return {"ok":true,"message":"Signed in as %s." % account.username}

func format_user_id(user_id:String) -> String:
	user_id=str(user_id)
	if _valid_user_id(user_id): return user_id
	if user_id.length()==8 and user_id[4]=="-" and user_id.substr(4,3).is_valid_int():
		return user_id.substr(5,3)+"-"+user_id.substr(0,4)
	return user_id.substr(0,3)+"-"+user_id.substr(3,4) if user_id.length()==7 else user_id

func get_user_id() -> String:
	return str(account.get("user_id",""))

func find_account_by_user_id(value:String) -> Dictionary:
	var requested=value.strip_edges()
	if not _valid_user_id(requested): return {}
	for record in _read_accounts().values():
		if str(record.get("user_id",""))==requested:
			return {"username":record.get("username",""),"user_id":requested,"created_at":record.get("created_at",0)}
	return {}

func get_remembered_username() -> String:
	return remembered_username

func can_quick_login() -> bool:
	if not local_accounts_enabled: return false
	return device_unlock_enabled and FileAccess.file_exists(SESSION_PATH)

func quick_login() -> Dictionary:
	if not local_accounts_enabled: return {"ok":false,"message":"Device unlock requires a server session."}
	if not can_quick_login():
		return {"ok":false,"message":"Enable Remember this device after signing in first."}
	if restore_session():
		return {"ok":true,"message":"Device unlock successful. Signed in as %s." % account.username}
	return {"ok":false,"message":"This device session expired. Sign in with your password."}

func biometric_available() -> bool:
	# Native Android/iOS biometric plugins can register this singleton without
	# changing the authentication contract. The free Godot build currently uses
	# the protected device-session fallback above until that bridge is installed.
	return Engine.has_singleton("BiometricAuth")

func biometric_login() -> Dictionary:
	if not biometric_available():
		return {"ok":false,"message":"Biometric unlock is not available in this build. Use Device Unlock or your password."}
	var bridge=Engine.get_singleton("BiometricAuth")
	if not bridge.has_method("authenticate"):
		return {"ok":false,"message":"Biometric provider is unavailable."}
	var approved=bridge.authenticate("Unlock Ironclad")
	if approved is bool and approved:
		return quick_login()
	return {"ok":false,"message":"Biometric verification was not completed."}

func request_password_reset(_username:String) -> Dictionary:
	# There is no email service. Recovery uses the one-time codes issued at registration.
	return {"ok":false,"message":"Use a recovery code from when you registered (Forgot password > recovery code)."}

## Remembers only the username (never a password or token) for the sign-in form.
func remember(username:String, device:bool) -> void:
	remembered_username=username.strip_edges()
	device_unlock_enabled=device
	_save_preferences()

func logout():
	account={}
	session_token=""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SESSION_PATH))
	auth_changed.emit(account)

func restore_session() -> bool:
	if not local_accounts_enabled: return false
	var saved=_read_json(SESSION_PATH)
	if saved.is_empty() or int(saved.get("expires_at",0)) < Time.get_unix_time_from_system():
		return false
	var accounts=_read_accounts()
	var key=str(saved.get("username","")).to_lower()
	if not accounts.has(key): return false
	account=accounts[key]
	session_token=str(saved.get("token",""))
	auth_changed.emit(account)
	return true

func is_authenticated() -> bool:
	return not account.is_empty() and not session_token.is_empty()

func _read_accounts() -> Dictionary:
	var accounts=_read_json(STORE_PATH)
	var used:Dictionary={}
	var changed=false
	for key in accounts.keys():
		var record:Dictionary=accounts[key]
		var id=str(record.get("user_id",""))
		if not _valid_user_id(id) or used.has(id):
			id=_generate_user_id(accounts,used)
			record["user_id"]=id
			accounts[key]=record
			changed=true
		used[id]=true
	if changed: _write_json(STORE_PATH,accounts)
	return accounts

func _generate_user_id(accounts:Dictionary, reserved:Dictionary={}) -> String:
	var used:Dictionary=reserved.duplicate()
	var highest_suffix:=USER_ID_START_SUFFIX
	for record in accounts.values():
		var existing=str(record.get("user_id",""))
		var parsed=_parse_user_id(existing)
		if not parsed.is_empty():
			used[existing]=true
			highest_suffix=max(highest_suffix,int(parsed.suffix))
	for suffix in range(USER_ID_START_SUFFIX,highest_suffix+2):
		var available:Array=[]
		for prefix in range(USER_ID_PREFIX_COUNT):
			var candidate="%03d-%04d" % [suffix,prefix]
			if not used.has(candidate): available.append(candidate)
		if not available.is_empty(): return available[randi() % available.size()]
	return ""

func _valid_user_id(value:String) -> bool:
	var parsed=_parse_user_id(value)
	return not parsed.is_empty()

func _parse_user_id(value:String) -> Dictionary:
	var parts=value.strip_edges().split("-")
	if parts.size()!=2 or parts[0].length()!=3 or parts[1].length()!=4: return {}
	if not parts[0].is_valid_int() or not parts[1].is_valid_int(): return {}
	if int(parts[0])<USER_ID_START_SUFFIX or int(parts[1])<0 or int(parts[1])>=USER_ID_PREFIX_COUNT: return {}
	return {"suffix":parts[0],"prefix":parts[1]}

func _load_preferences():
	var prefs=_read_json(PREFS_PATH)
	remembered_username=str(prefs.get("username",""))
	device_unlock_enabled=bool(prefs.get("remember_device",false))

func _save_preferences() -> bool:
	return _write_json(PREFS_PATH,{"username":remembered_username,"remember_device":device_unlock_enabled})

func _read_json(path:String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var file=FileAccess.open(path,FileAccess.READ)
	var parsed=JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}

func _write_json(path:String, value:Dictionary):
	var file=FileAccess.open(path,FileAccess.WRITE)
	if file==null:
		return false
	file.store_string(JSON.stringify(value))
	return true
