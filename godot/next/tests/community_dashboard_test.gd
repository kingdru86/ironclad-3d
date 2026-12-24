extends SceneTree
func _initialize(): call_deferred("verify")

func verify():
	var app=load("res://scripts/bootstrap.gd").new(); root.add_child(app)
	for dimensions in [Vector2i(591,1280),Vector2i(1280,960),Vector2i(390,844)]:
		root.size=dimensions
		for item in app.appearance.THEMES:
			app.appearance.select_theme(item[0]); app.show_home()
			await process_frame; await process_frame
			var shell=app.ui.get_child(app.ui.get_child_count()-1)
			assert(shell.name=="CommunityShell")
			assert(shell.columns.get_child_count()==3)
			var left=shell.columns.get_child(0).get_global_rect(); var middle=shell.columns.get_child(1).get_global_rect(); var right=shell.columns.get_child(2).get_global_rect()
			assert(left.end.x<=middle.position.x); assert(middle.end.x<=right.position.x)
			assert(shell.center.find_child("ActivityCenter",false,false)!=null and shell.center.get_child(0).name in ["HeaderBanner","ActivityCenter"])
	assert(not app.module_manager.disable("core-social"))
	assert(app.module_manager.disable("community-dashboard")); app.show_home(); await process_frame
	assert(app.module_manager.build_ui("social.activity",app.dashboard_context())==null)
	assert(app.module_manager.enable("community-dashboard")); app.show_home(); await process_frame
	assert(app.ui.get_child(app.ui.get_child_count()-1).name=="CommunityShell")
	app.queue_free(); await process_frame
	print("PASS: 15 themes × 3 responsive sizes; shared three-column layout; disable/re-enable baseline")
	quit()
