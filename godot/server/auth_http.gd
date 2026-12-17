extends Node

## Small HTTP/JSON authentication service hosted by the Godot dedicated server.
## This is intentionally part of the server application; there is no PHP runtime.

var listener := TCPServer.new()
var clients:Array[Dictionary] = []
var accounts:Dictionary = {}
var path := ""
var port := 8080
var credentials := preload("auth_crypto.gd").new()
var login_attempts:Dictionary={}
var repository
var storage_failed:=false
var update_distribution
var http_extensions:Array=[]

func start() -> bool:
	randomize()
	path = OS.get_environment("DATA_DIR") if OS.has_environment("DATA_DIR") else "user://"
	DirAccess.make_dir_recursive_absolute(path)
	if not _load(): return false
	if not load_http_extensions(): return false
	var update_dir:=OS.get_environment("UPDATE_DIR")
	if not update_dir.is_empty():
		var distribution_script=load("res://update_distribution.gd")
		if distribution_script==null: return false
		update_distribution=distribution_script.new(); update_distribution.directory=update_dir
	port = int(OS.get_environment("HTTP_PORT")) if OS.has_environment("HTTP_PORT") else 8080
	return listener.listen(port) == OK

func _process(_delta):
	while listener.is_connection_available():
		var incoming=listener.take_connection()
		if clients.size()>=64: incoming.disconnect_from_host(); continue
		clients.append({"socket":incoming, "buffer":PackedByteArray(), "started":Time.get_ticks_msec()})
	for client in clients.duplicate():
		var socket:StreamPeerTCP = client.socket
		if socket.get_status() == StreamPeerTCP.STATUS_NONE:
			clients.erase(client); continue
		if client.has("download"):
			if update_distribution.send(client): clients.erase(client)
			elif Time.get_ticks_msec()-int(client.started)>10000:
				client.download.close(); socket.disconnect_from_host(); clients.erase(client)
			continue
		if socket.get_available_bytes() > 0:
			client.buffer.append_array(socket.get_data(mini(socket.get_available_bytes(),65537))[1])
		var request_parts=client.buffer.get_string_from_utf8().get_slice("\r\n",0).split(" ")
		var request_limit=body_limit_for(str(request_parts[1]) if request_parts.size()>1 else "")+4096
		if client.buffer.size()>request_limit:
			_reply(socket,413,{"ok":false,"error":"Request too large."}); clients.erase(client); continue
		if _handle(client): clients.erase(client)
		elif Time.get_ticks_msec() - int(client.started) > 10000:
			clients.erase(client); socket.disconnect_from_host()

func _handle(client:Dictionary) -> bool:
	var raw:String = client.buffer.get_string_from_utf8()
	var split := raw.find("\r\n\r\n")
	if split < 0: return false
	var header := raw.substr(0, split)
	var lines := header.split("\r\n")
	var request := lines[0].split(" ")
	if request.size() < 2: return _reply(client.socket, 400, {"ok":false,"error":"bad request"})
	if request[0]=="GET" and update_distribution!=null:
		if update_distribution.begin(request[1].get_slice("?",0),client): return false
	var length := 0
	var length_seen:=false
	for line in lines:
		if line.to_lower().begins_with("transfer-encoding:"): return _reply(client.socket,400,{"ok":false,"error":"Unsupported transfer encoding."})
		if line.to_lower().begins_with("content-length:"):
			var value:=line.substr(line.find(":")+1).strip_edges()
			var body_limit=body_limit_for(request[1])
			if length_seen or not value.is_valid_int() or int(value)<0 or int(value)>body_limit: return _reply(client.socket,400,{"ok":false,"error":"Invalid content length."})
			length_seen=true; length=int(value)
	var body := raw.substr(split + 4)
	if body.to_utf8_buffer().size() < length: return false
	var json:Dictionary = {}
	if not body.is_empty():
		var parsed = JSON.parse_string(body)
		if not parsed is Dictionary: return _reply(client.socket,400,{"ok":false,"error":"JSON object required."})
		json = parsed
	var result := _route(request[0], request[1], lines, json)
	return _reply(client.socket, int(result.code), result.body)

func _route(method:String, endpoint:String, headers:PackedStringArray, body:Dictionary) -> Dictionary:
	if repository!=null:
		var current:Dictionary=repository.load_accounts()
		if not current.get("ok",false): return {"code":503,"body":{"ok":false,"error":"Account storage unavailable."}}
		accounts=current.accounts
	var previous:=accounts.duplicate(true)
	storage_failed=false
	var response:=_dispatch(method,endpoint,headers,body)
	if storage_failed:
		accounts=previous
		return {"code":503,"body":{"ok":false,"error":"Account storage unavailable. Try again."}}
	return response

func _dispatch(method:String, endpoint:String, headers:PackedStringArray, body:Dictionary) -> Dictionary:
	var query := ""
	if endpoint.contains("?"):
		query = endpoint.get_slice("?", 1); endpoint = endpoint.get_slice("?", 0)
	var token := _header(headers, "authorization").replace("Bearer ", "").strip_edges()
	var username := _user_for_token(token)
	if method == "OPTIONS": return {"code":204,"body":{}}
	if endpoint == "/v1/auth/register" and method == "POST":
		var name := str(body.get("username", "")).strip_edges().to_lower()
		var password := str(body.get("password", ""))
		if not name.is_valid_ascii_identifier() or name.length() < 3 or name.length() > 24 or password.length() < 8: return {"code":400,"body":{"ok":false,"error":"Use a valid username and an 8+ character password."}}
		if accounts.has(name): return {"code":409,"body":{"ok":false,"error":"Username is already registered."}}
		accounts[name] = {"username":name,"user_id":_new_user_id(),"password":_hash_password(password),"status":"","bio":"","privacy":"public","friends":[],"requests":[],"characters":[]}
		accounts[name].user_level = 10
		if not _save():
			accounts.erase(name)
			return {"code":503,"body":{"ok":false,"error":"Account storage unavailable."}}
		return _login(name)
	if endpoint == "/v1/auth/login" and method == "POST":
		var name := str(body.get("username", "")).strip_edges().to_lower()
		var attempts:Dictionary=login_attempts.get(name,{"count":0,"until":0})
		if Time.get_unix_time_from_system()>float(attempts.until): attempts={"count":0,"until":Time.get_unix_time_from_system()+60}
		if int(attempts.count)>=5: return {"code":429,"body":{"ok":false,"error":"Too many login attempts. Try again in one minute."}}
		attempts.count+=1; login_attempts[name]=attempts
		if not accounts.has(name) or not _verify_password(str(body.get("password", "")), str(accounts[name].get("password", ""))): return {"code":401,"body":{"ok":false,"error":"Invalid username or password."}}
		if not str(accounts[name].password).begins_with("pbkdf2-sha256$"):
			accounts[name].password = _hash_password(str(body.get("password", ""))); _save()
		login_attempts.erase(name)
		return _login(name)
	if endpoint == "/v1/auth/session" and username != "": return {"code":200,"body":{"ok":true,"account":_public_account(accounts[username])}}
	if username == "": return {"code":401,"body":{"ok":false,"error":"Session required."}}
	var account:Dictionary = accounts[username]
	for extension in http_extensions:
		if endpoint.begins_with(extension.prefix):
			return extension.provider.handle(method,endpoint+("?"+query if not query.is_empty() else ""),body,{"viewer":username,"friends":account.get("friends",[]),"user_level":int(account.get("user_level",10))})
	if endpoint == "/v1/auth/logout":
		var previous=account.duplicate(true)
		account.token_hash = ""; account.token_expires = 0
		if not _save():
			accounts[username]=previous
			return {"code":503,"body":{"ok":false,"error":"Session storage unavailable."}}
		return {"code":200,"body":{"ok":true}}
	if endpoint == "/v1/admin/accounts" and method == "GET":
		if int(account.get("user_level", 10)) < 40: return {"code":403,"body":{"ok":false,"error":"Administrator permission required."}}
		var rows:Array=[]
		for row in accounts.values(): rows.append(_public_account(row))
		return {"code":200,"body":{"ok":true,"accounts":rows}}
	if endpoint == "/v1/admin/account/level" and method == "POST":
		if int(account.get("user_level", 10)) < 40: return {"code":403,"body":{"ok":false,"error":"Administrator permission required."}}
		var target_admin := _resolve_user(str(body.get("user_id", "")))
		var new_level := int(body.get("user_level", 0))
		if target_admin == "" or new_level not in [10,20,30,40]: return {"code":400,"body":{"ok":false,"error":"Unknown account or reserved level."}}
		if target_admin == username and new_level < 40: return {"code":400,"body":{"ok":false,"error":"An administrator cannot demote their own account."}}
		accounts[target_admin].user_level=new_level; _save()
		return {"code":200,"body":{"ok":true,"account":_public_account(accounts[target_admin])}}
	if endpoint.begins_with("/v1/profile"):
		if method == "GET" and query != "":
			var lookup := query.get_slice("=", 1) if query.contains("=") else query
			var target := _resolve_user(lookup.uri_decode())
			if target == "": return {"code":404,"body":{"ok":false,"error":"Player not found."}}
			var target_account:Dictionary=accounts[target]
			if target != username and str(target_account.get("privacy","public")) == "friends" and not _are_friends(username,target):
				return {"code":403,"body":{"ok":false,"error":"This profile is visible to friends only."}}
			return {"code":200,"body":{"ok":true,"profile":_public_account(target_account)}}
		if method == "POST":
			account.status=str(body.get("status",account.status)); account.bio=str(body.get("bio",account.bio))
			var visibility:=str(body.get("privacy",account.get("privacy","public")))
			if visibility not in ["friends","public"]: return {"code":400,"body":{"ok":false,"error":"Privacy must be friends or public."}}
			account.privacy=visibility; _save()
		return {"code":200,"body":{"ok":true,"profile":_public_account(account)}}
	if endpoint == "/v1/friends": return {"code":200,"body":{"ok":true,"friends":_friend_profiles(account.friends),"requests":_friend_profiles(account.requests)}}
	if endpoint == "/v1/friends/request" and method == "POST":
		var target := _resolve_user(str(body.get("user_id", "")))
		if not accounts.has(target) or target == username: return {"code":404,"body":{"ok":false,"error":"Player not found."}}
		if username not in accounts[target].requests and username not in account.friends: accounts[target].requests.append(username); _save()
		return {"code":200,"body":{"ok":true}}
	if endpoint == "/v1/friends/respond" and method == "POST":
		var requester := _resolve_user(str(body.get("user_id", "")))
		var accept := bool(body.get("accept", false))
		if requester == "" or requester not in account.requests: return {"code":404,"body":{"ok":false,"error":"Friend request not found."}}
		account.requests.erase(requester)
		if accept:
			if requester not in account.friends: account.friends.append(requester)
			if username not in accounts[requester].friends: accounts[requester].friends.append(username)
		_save(); return {"code":200,"body":{"ok":true,"accepted":accept}}
	if endpoint == "/v1/characters":
		if method == "POST": account.characters.append({"name":str(body.get("name","")),"class":str(body.get("class","Warrior")),"payload":body.get("payload",{})}); _save()
		return {"code":200,"body":{"ok":true,"characters":account.characters}}
	return {"code":404,"body":{"ok":false,"error":"Not found."}}

func _login(name:String) -> Dictionary:
	var token := credentials.token()
	var previous=accounts[name].duplicate(true)
	accounts[name].token_hash = token.sha256_text(); accounts[name].erase("token"); accounts[name].token_expires = Time.get_unix_time_from_system() + 2592000
	if not _save():
		accounts[name]=previous
		return {"code":503,"body":{"ok":false,"error":"Session storage unavailable."}}
	return {"code":200,"body":{"ok":true,"token":token,"account":_public_account(accounts[name])}}

func _user_for_token(token:String) -> String:
	if token.length()!=64 or not token.is_valid_hex_number(): return ""
	for name in accounts:
		if str(accounts[name].get("token_hash", "")) == token.sha256_text() and int(accounts[name].get("token_expires", 0)) > Time.get_unix_time_from_system(): return name
	return ""

func _new_user_id() -> String:
	var used := {}
	for row in accounts.values(): used[str(row.get("user_id", ""))] = true
	for attempt in range(100000):
		var digits := []
		while digits.size() < 7:
			var digit := randi() % 10
			if digit not in digits: digits.append(digit)
		var value := "%d%d%d-%d%d%d%d" % [digits[0],digits[1],digits[2],digits[3],digits[4],digits[5],digits[6]]
		if value not in used: return value
	return "000-0000"

func _hash_password(password:String) -> String:
	return credentials.hash_password(password)

func _verify_password(password:String, encoded:String) -> bool:
	if encoded.begins_with("pbkdf2-sha256$"): return credentials.verify(password,encoded)
	if encoded.contains(":"):
		var salt := encoded.get_slice(":", 0)
		return encoded == salt + ":" + (salt + password).sha256_text()
	# One-time compatibility for accounts created by the prototype. Successful login
	# is upgraded to a salted hash immediately.
	return encoded == password.sha256_text()

func _resolve_user(value:String) -> String:
	var needle := value.strip_edges().to_lower()
	for name in accounts:
		if name == needle or str(accounts[name].get("user_id", "")).to_lower() == needle: return name
	return ""

func _public_account(row:Dictionary) -> Dictionary:
	var level:=int(row.get("user_level", 10))
	return {"username":str(row.get("username", "")),"user_id":str(row.get("user_id", "")),"status":str(row.get("status", "")),"bio":str(row.get("bio", "")),"privacy":str(row.get("privacy", "public")),"user_level":level,"rank":_rank_for_level(level),"online":int(row.get("token_expires", 0)) > Time.get_unix_time_from_system()}

func _are_friends(first:String, second:String) -> bool:
	return second in accounts.get(first, {}).get("friends", [])

func _rank_for_level(level:int) -> String:
	if level >= 40: return "Administrator"
	if level >= 30: return "Moderator"
	if level >= 20: return "Staff"
	return "Player"

func _friend_profiles(names:Array) -> Array:
	var result:Array = []
	for name in names:
		if accounts.has(name): result.append(_public_account(accounts[name]))
	return result

func _header(headers:PackedStringArray, name:String) -> String:
	for line in headers:
		if line.to_lower().begins_with(name + ":"): return line.substr(line.find(":") + 1).strip_edges()
	return ""

func _reply(socket:StreamPeerTCP, code:int, body:Dictionary) -> bool:
	var text := JSON.stringify(body)
	var response := "HTTP/1.1 %d OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nAccess-Control-Allow-Origin: *\r\nAccess-Control-Allow-Headers: Content-Type, Authorization\r\nConnection: close\r\n\r\n%s" % [code, text.to_utf8_buffer().size(), text]
	socket.put_data(response.to_utf8_buffer()); socket.disconnect_from_host(); return true

func _load() -> bool:
	var backend:=OS.get_environment("AUTH_STORAGE")
	if backend not in ["","json"]:
		if not backend.is_valid_ascii_identifier(): return false
		var manifest_path:="res://storage/"+backend+"/manifest.json"
		if not FileAccess.file_exists(manifest_path): return false
		var manifest=JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
		if not manifest is Dictionary or manifest.get("core_api","")!="1": return false
		var entrypoint:=str(manifest.get("entrypoint",""))
		if not entrypoint.is_valid_filename() or not entrypoint.ends_with(".gd"): return false
		var script_path:=manifest_path.get_base_dir().path_join(entrypoint)
		if not ResourceLoader.exists(script_path): return false
		var provider_script=load(script_path)
		if not provider_script is Script or not provider_script.can_instantiate(): return false
		repository=provider_script.new()
		if not repository.has_method("load_accounts") or not repository.has_method("save_accounts"): return false
		repository.query_directory=path.path_join("auth_queries")
		var loaded:Dictionary=repository.load_accounts()
		if not loaded.get("ok",false): return false
		accounts=loaded.accounts
		if accounts.is_empty() and repository.revision==0 and FileAccess.file_exists(path.path_join("accounts.json")):
			if OS.get_environment("AUTH_IMPORT_JSON")!="1":
				push_error("Legacy accounts exist. Back them up and explicitly enable AUTH_IMPORT_JSON for import.")
				return false
			if not _load_legacy(): return false
			if not repository.save_accounts(accounts): return false
		return _normalize_accounts()
	return _load_legacy()

func _load_legacy() -> bool:
	if not FileAccess.file_exists(path.path_join("accounts.json")): return true
	var file := FileAccess.open(path.path_join("accounts.json"), FileAccess.READ)
	if not file: return false
	var parser:=JSON.new()
	if parser.parse(file.get_as_text())!=OK: return false
	var parsed=parser.data
	if not parsed is Dictionary: return false
	accounts=parsed
	return _normalize_accounts()

func _normalize_accounts() -> bool:
	for name in accounts:
		if not accounts[name] is Dictionary: return false
		if accounts[name].has("token"):
			accounts[name].erase("token"); accounts[name].token_expires=0
		if not accounts[name].has("user_level"): accounts[name].user_level=10
		if not accounts[name].has("user_id"): accounts[name].user_id=_new_user_id()
		if not accounts[name].has("friends"): accounts[name].friends=[]
		if not accounts[name].has("requests"): accounts[name].requests=[]
		if not accounts[name].has("privacy"): accounts[name].privacy="public"
	return true

func _save() -> bool:
	var success:=_persist()
	if not success: storage_failed=true
	return success

func _persist() -> bool:
	if repository!=null: return repository.save_accounts(accounts)
	var file:=FileAccess.open(path.path_join("accounts.json.tmp"),FileAccess.WRITE)
	if not file: return false
	file.store_string(JSON.stringify(accounts)); file.flush()
	var success:=file.get_error()==OK
	file.close()
	return success and DirAccess.rename_absolute(path.path_join("accounts.json.tmp"),path.path_join("accounts.json"))==OK

func load_http_extensions() -> bool:
	var catalog=OS.get_environment("HTTP_MODULE_CATALOG") if OS.has_environment("HTTP_MODULE_CATALOG") else "res://modules/catalog.json"
	if catalog.is_empty(): return true
	if not FileAccess.file_exists(catalog): return not OS.has_environment("HTTP_MODULE_CATALOG")
	var manifests=JSON.parse_string(FileAccess.get_file_as_string(catalog))
	if not manifests is Array: return false
	for source in manifests:
		if not FileAccess.file_exists(str(source)): return false
		var manifest=JSON.parse_string(FileAccess.get_file_as_string(source))
		if not manifest is Dictionary or manifest.get("core_api",0)!=1: return false
		var entry=str(manifest.get("entrypoint",""))
		if not entry.is_valid_filename(): return false
		var script=load(str(source).get_base_dir().path_join(entry))
		if script==null: return false
		var provider=script.new()
		if not provider.has_method("handle") or not provider.has_method("initialize"): return false
		var store=preload("module_document_store.gd").new()
		if not store.configure(str(manifest.id),path,repository): return false
		if not provider.initialize(path,store): return false
		var prefix=str(manifest.get("route_prefix",""))
		if not prefix.begins_with("/v1/") or not prefix.ends_with("/"): return false
		http_extensions.append({"prefix":prefix,"provider":provider,"limit":clampi(int(manifest.get("max_request_bytes",60000)),60000,1000000)})
	return true

func body_limit_for(endpoint:String) -> int:
	for extension in http_extensions:
		if endpoint.begins_with(extension.prefix): return int(extension.limit)
	return 60000
