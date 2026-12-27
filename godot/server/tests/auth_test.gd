extends SceneTree
var failures:=0

func _initialize():
	var service=load("res://auth_http.gd").new()
	var credentials=load("res://auth_crypto.gd").new()
	var vector="pbkdf2-sha256$600000$00000000000000000000000000000000$f337a6dec0b6c7d840803be71a2971ab2165f9e55a8323a032ebb62f7cfdd2f6"
	check(credentials.verify("password123",vector),"PBKDF2 matches Python hashlib reference")
	check(not credentials.verify("wrong",vector),"wrong password rejected")
	service.path=OS.get_environment("AUTH_TEST_DIR")
	if service.path.is_empty():
		printerr("AUTH_TEST_DIR is required; refusing to write into the source project")
		service.free(); quit(1); return
	DirAccess.make_dir_recursive_absolute(service.path)
	var response=service._route("POST","/v1/auth/register",PackedStringArray(),{"username":"alice","password":"password123","user_level":40})
	check(response.code==200,"registration succeeds")
	check(response.body.account.user_level==10,"registration cannot select administrator rank")
	var token:String=response.body.token
	check(token.length()==64,"256-bit token generated")
	check(service._user_for_token("")=="","empty token rejected")
	check(service._user_for_token(token)=="alice","valid session accepted")
	check(not service.accounts.alice.has("token"),"raw token not stored")
	check(service._route("POST","/v1/auth/register",PackedStringArray(),{"username":"alice","password":"password123"}).code==409,"duplicate rejected")
	var restored=load("res://auth_http.gd").new()
	restored.path=service.path; restored._load()
	check(restored._user_for_token(token)=="alice","session survives repository reload")
	restored.accounts.alice.sessions[0].expires=0
	check(restored._user_for_token(token)=="","expired token rejected")
	restored._load()
	check(restored.accounts.alice.password.begins_with("pbkdf2-sha256$600000$"),"password persisted with the full slow KDF")
	check(service.ctx.passwords.rounds==600000,"an online server keeps the full work factor")
	var light=load("res://auth_crypto.gd").new()
	light.iterations=1000
	var quick: String = light.hash_password("password123")
	check(quick.begins_with("pbkdf2-sha256$1000$") and light.verify("password123",quick) and light.verify("password123",vector),"Single Player's light hashes verify, and so do older full ones")
	check(not credentials.verify("password123",quick),"a full-strength server refuses a light hash")
	var headers=PackedStringArray(["Authorization: Bearer "+token])
	check(restored._route("POST","/v1/auth/logout",headers,{}).code==200,"logout succeeds")
	check(restored._user_for_token(token)=="","logged-out token rejected")
	restored._load()
	check(restored._user_for_token(token)=="","revocation survives reload")
	for attempt in range(5):
		check(restored._route("POST","/v1/auth/login",PackedStringArray(),{"username":"missing","password":"wrong"}).code==401,"failed login rejected")
	check(restored._route("POST","/v1/auth/login",PackedStringArray(),{"username":"missing","password":"wrong"}).code==429,"repeated login throttled")
	var file=FileAccess.open(service.path.path_join("accounts.json"),FileAccess.WRITE)
	file.store_string("invalid json"); file.close()
	check(not restored._load(),"corrupt database fails closed")
	service.path=service.path.path_join("missing-parent/child")
	check(service._login("alice").code==503,"session not issued on storage failure")
	service.free(); restored.free()
	if failures==0: print("PASS: authentication security regression checks")
	quit(0 if failures==0 else 1)

func check(condition:bool, message:String):
	if not condition:
		failures+=1
		printerr("FAIL: "+message)
