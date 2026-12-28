extends SceneTree
## Build tool: writes the third-party notices to the file named by NOTICE_PATH.
func _initialize():
	var f=FileAccess.open(OS.get_environment("NOTICE_PATH"),FileAccess.WRITE)
	if f == null:
		push_error("Cannot write the notices file named by NOTICE_PATH.")
		quit(1)
		return
	f.store_line(Engine.get_license_text())
	f.store_line(JSON.stringify(Engine.get_copyright_info(),"  "))
	f.store_line(JSON.stringify(Engine.get_license_info(),"  "))
	f.close()
	quit()
