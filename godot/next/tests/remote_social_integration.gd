extends SceneTree
func _initialize(): call_deferred("verify")
func verify():
	var url=OS.get_environment("COMMUNITY_TEST_URL")
	if url.is_empty(): printerr("COMMUNITY_TEST_URL required"); quit(1); return
	var remote=load("res://scripts/remote_auth_service.gd").new(); root.add_child(remote); remote.api_url=url
	remote.request_register("gd_"+str(Time.get_ticks_usec()),"Test-password-789")
	var response:Dictionary=await remote.completed
	if not response.get("ok",false): fail("Godot registration failed: "+str(response)); return
	remote.request_json("/v1/activity/posts",{"body":"Posted by the actual Godot transport","visibility":"public"})
	response=await remote.completed
	if not response.get("ok",false): fail("Godot post failed"); return
	remote.load_profile(); remote.list_friends(); remote.request_json("/v1/activity/feed?filter=all",{},true,HTTPClient.METHOD_GET)
	var paths:Array=[]
	for index in range(3):
		response=await remote.completed
		if not response.get("ok",false): fail("Queued Godot request failed"); return
		paths.append(response.path)
		if str(response.path).begins_with("/v1/activity/") and not response.has("activities"): fail("Activity data was lost by the transport adapter"); return
	if paths!=["/v1/profile","/v1/friends","/v1/activity/feed?filter=all"]: fail("Godot request queue order changed"); return
	remote.request_json("/v1/avatars/select",{"avatar_id":"female-guardian"})
	response=await remote.completed
	if not response.get("ok",false) or response.get("avatar",{}).get("id","")!="female-guardian": fail("Godot avatar selection failed"); return
	remote.logout(); response=await remote.completed
	if not response.get("ok",false) or not remote.session_token.is_empty(): fail("Godot logout did not clear session"); return
	remote.queue_free(); await process_frame
	print("PASS: actual Godot HTTP transport registration, queued profile/friends/feed, posting, avatar selection and logout")
	quit()
func fail(message:String): printerr("FAIL: "+message); quit(1)
