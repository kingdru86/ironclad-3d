extends SceneTree
func _initialize():
	var f=FileAccess.open(OS.get_environment("NOTICE_PATH"),FileAccess.WRITE)
	f.store_line(Engine.get_license_text())
	f.store_line(JSON.stringify(Engine.get_copyright_info(),"  "))
	f.store_line(JSON.stringify(Engine.get_license_info(),"  "))
	f.close()
	quit()
