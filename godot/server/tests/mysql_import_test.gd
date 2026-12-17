extends SceneTree

func _initialize():
	var service=load("res://auth_http.gd").new()
	service.path=OS.get_environment("AUTH_TEST_DIR")
	if OS.get_environment("AUTH_TEST_PHASE")=="outage":
		if service._load(): fail("Database outage must fail closed"); return
	else:
		OS.set_environment("AUTH_IMPORT_JSON","0")
		if service._load(): fail("Import must require explicit opt-in"); return
		OS.set_environment("AUTH_IMPORT_JSON","1")
		if not service._load(): fail("Explicit legacy import failed"); return
		if not service.accounts.has("legacy") or service.accounts.legacy.bio!="Imported": fail("Legacy data was lost"); return
		if not FileAccess.file_exists(service.path.path_join("accounts.json")): fail("Source backup was removed"); return
		# Existing DB records win on subsequent boots, even when old file changes.
		var file=FileAccess.open(service.path.path_join("accounts.json"),FileAccess.WRITE)
		file.store_string("{}"); file.close()
		if not service._load() or not service.accounts.has("legacy"): fail("Legacy file overwrote MySQL data"); return
	service.free()
	print("PASS: MySQL "+OS.get_environment("AUTH_TEST_PHASE"))
	quit(0)

func fail(message:String):
	printerr("FAIL: "+message)
	quit(1)
