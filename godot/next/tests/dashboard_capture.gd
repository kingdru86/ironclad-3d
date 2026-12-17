extends SceneTree

func _initialize(): call_deferred("capture")

func capture():
	var size=Vector2i(591,1280)
	if OS.get_environment("DASHBOARD_WIDTH")!="": size.x=int(OS.get_environment("DASHBOARD_WIDTH"))
	if OS.get_environment("DASHBOARD_HEIGHT")!="": size.y=int(OS.get_environment("DASHBOARD_HEIGHT"))
	root.size=size
	var app=load("res://scripts/bootstrap.gd").new(); root.add_child(app)
	app.appearance.select_theme(OS.get_environment("DASHBOARD_THEME") if OS.get_environment("DASHBOARD_THEME")!="" else "aries")
	app.appearance.select_header("theme")
	app.auth.account={"username":"kingdru","user_id":"101-2345","rank":"Administrator"}
	var portraits=app.module_manager.modules["profile-avatars"].provider
	portraits.choices={"kingdru":"neutral-wanderer","Mara":"female-ranger","Damon":"male-wanderer","Alex":"female-guardian"}
	app.social.add_game("ironclad-new-world")
	app.social.friends=["Mara","Damon","Alex"]
	app.social.presence={"Mara":{"state":"online","game":""},"Damon":{"state":"in_game","game":"Ironclad New World"},"Alex":{"state":"offline","game":""}}
	# Explicit visual-test fixtures only; these are never seeded into a live feed.
	var provider=app.module_manager.modules["community-dashboard"].provider
	provider.model.viewer="kingdru"
	provider.model.entries=[{"id":"fixture-achievement","author":"Mara","kind":"achievement","body":"Unlocked a new achievement.","title":"Master of the Arena","created_at":int(Time.get_unix_time_from_system())-300,"comments":[],"reactions":[]},{"id":"fixture-pvp","author":"Damon","kind":"pvp","body":"Won a ranked PvP battle.","title":"10 consecutive victories","created_at":int(Time.get_unix_time_from_system())-1200,"comments":[],"reactions":[]}]
	app.show_home(); provider.model.message=""; provider.model.changed.emit()
	var screen=OS.get_environment("DASHBOARD_SCREEN")
	if screen=="profile": app.show_profile()
	var shell=app.ui.get_child(app.ui.get_child_count()-1)
	shell.page.get_child(shell.page.get_child_count()-1).text+=" · Preview data"
	await process_frame; await process_frame
	await create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	var directory=OS.get_environment("DASHBOARD_CAPTURE_DIR")
	if directory.is_empty(): printerr("DASHBOARD_CAPTURE_DIR required"); quit(1); return
	DirAccess.make_dir_recursive_absolute(directory)
	var image=root.get_texture().get_image()
	var path=directory.path_join(("profile-" if screen=="profile" else "dashboard-")+app.appearance.selected+"-"+str(size.x)+".png")
	if image.save_png(path)!=OK: quit(1); return
	print("Saved actual Godot dashboard: "+path)
	app.queue_free(); await process_frame; quit()
