extends SceneTree

var failures:=0

func _initialize():
	var directory:=OS.get_environment("AUTH_TEST_DIR")
	if directory.is_empty(): printerr("AUTH_TEST_DIR required"); quit(1); return
	var adapter=load("res://storage/mysql/repository.gd").new()
	adapter.query_directory=directory.path_join("queries")
	var original:Dictionary=adapter.load_accounts()
	check(original.get("ok",false),"connect to real MySQL and apply schema")
	if not original.get("ok",false): quit(1); return
	var phase:=OS.get_environment("AUTH_TEST_PHASE")
	if phase=="restart":
		check(original.accounts.has("alice"),"account survives MySQL process restart")
		check(original.accounts.alice.bio=="MySQL persistence ✓ '; DROP TABLE ironclad_auth_accounts; --", "Unicode and SQL-like input survive restart")
		print_result(); return
	check(original.accounts.is_empty(),"isolated empty database")
	var fixture={"alice":{"username":"alice","user_id":"101-2345","password":"legacyhash","bio":"MySQL persistence ✓ '; DROP TABLE ironclad_auth_accounts; --","status":"Online","friends":[],"requests":[],"characters":[],"user_level":10}}
	check(adapter.save_accounts(fixture),"transaction persists account")
	var document:Dictionary=adapter.load_document("module-test","preferences")
	check(document.get("ok",false) and not document.exists,"missing namespaced document is explicit")
	check(adapter.save_document("module-test","preferences",{"portrait":"female-ranger"},0),"module document persists")
	document=adapter.load_document("module-test","preferences")
	check(document.get("ok",false) and document.data.portrait=="female-ranger" and int(document.revision)==1,"module document reads with revision")
	check(not adapter.save_document("module-test","preferences",{"portrait":"forged"},0),"stale module document cannot overwrite")
	check(adapter.save_document("module-test","doomed",{"data":"x"},0) and adapter.delete_document("module-test","doomed"),"module document deletes")
	document=adapter.load_document("module-test","doomed")
	check(document.get("ok",false) and not document.exists,"deleted module document is gone")
	check(adapter.delete_document("module-test","doomed"),"deleting a missing module document succeeds")
	check(adapter.save_document("module-test","doomed",{"data":"y"},0),"a deleted module document can be created again")
	var second=load("res://storage/mysql/repository.gd").new()
	second.query_directory=adapter.query_directory
	var loaded:Dictionary=second.load_accounts()
	check(loaded.get("ok",false) and loaded.accounts.size()==1 and loaded.accounts.has("alice"),"independent adapter reads account")
	if loaded.get("ok",false) and loaded.accounts.has("alice"):
		check(loaded.accounts.alice.bio==fixture.alice.bio and loaded.accounts.alice.user_id==fixture.alice.user_id and int(loaded.accounts.alice.user_level)==10,"independent adapter preserves fields")
	check(adapter.save_accounts(fixture),"current revision commits")
	check(not second.save_accounts({}),"stale writer rejected")
	loaded=second.load_accounts()
	var invalid:Dictionary=fixture.duplicate(true)
	invalid.bob=fixture.alice.duplicate(true); invalid.bob.username="bob"
	check(not second.save_accounts(invalid),"duplicate public ID rejected by database")
	loaded=second.load_accounts()
	check(loaded.accounts.size()==1 and loaded.accounts.has("alice") and loaded.accounts.alice.bio==fixture.alice.bio,"failed transaction restores previous rows")
	# Explicit one-time legacy import into a separate fresh database is tested by
	# the runner; here a malformed client config must never reset persisted data.
	second.defaults_file=directory.path_join("missing.cnf")
	check(not second.load_accounts().get("ok",false),"configuration failure fails closed")
	print_result()

func check(condition:bool, message:String):
	if not condition: failures+=1; printerr("FAIL: "+message)

func print_result():
	if failures==0: print("PASS: MySQL repository "+OS.get_environment("AUTH_TEST_PHASE"))
	quit(0 if failures==0 else 1)
