extends SceneTree

func _initialize():
	var service=load("res://auth_http.gd").new()
	service.path=OS.get_environment("AUTH_TEST_DIR")
	if service.path.is_empty(): printerr("AUTH_TEST_DIR required"); quit(1); return
	if DirAccess.dir_exists_absolute("res://storage/mysql"):
		printerr("FAIL: test requires the MySQL adapter physically absent"); service.free(); quit(1); return
	OS.set_environment("AUTH_STORAGE","json")
	if not service._load(): printerr("FAIL: core cannot load with adapter removed"); service.free(); quit(1); return
	OS.set_environment("AUTH_STORAGE","mysql")
	if service._load(): printerr("FAIL: missing configured provider was silently ignored"); service.free(); quit(1); return
	service.free()
	print("PASS: optional storage removal and missing dependency handling")
	quit(0)
