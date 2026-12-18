extends SceneTree
var failures:=0

func _initialize():
	var directory=OS.get_environment("AUTH_TEST_DIR")
	if directory.is_empty(): printerr("AUTH_TEST_DIR required"); quit(1); return
	var provider=load("res://modules/activity-center/server.gd").new()
	check(provider.initialize(directory),"module initializes")
	var alice={"viewer":"alice","friends":["bob"],"user_level":10}
	var bob={"viewer":"bob","friends":["alice"],"user_level":10}
	var charlie={"viewer":"charlie","friends":[],"user_level":10}
	check(provider.handle("POST","/v1/activity/posts",{"body":"Friends report","visibility":"friends","author":"forged"},alice).code==200,"post persists")
	check(provider.state.posts[0].author=="alice","author comes from authenticated context")
	var id=str(provider.state.posts[0].id)
	check(provider.handle("GET","/v1/activity/feed?filter=all",{},bob).body.activities.size()==1,"friend can read")
	check(provider.handle("GET","/v1/activity/feed?filter=all",{},charlie).body.activities.is_empty(),"outsider cannot read private activity")
	check(provider.handle("POST","/v1/activity/comment",{"id":id,"body":"hidden"},charlie).code==404,"outsider cannot comment")
	check(provider.handle("POST","/v1/activity/react",{"id":id},charlie).code==404,"outsider cannot react")
	check(provider.handle("POST","/v1/activity/comment",{"id":id,"body":"See you there"},bob).code==200,"friend comments")
	check(provider.handle("POST","/v1/activity/react",{"id":id},bob).code==200,"friend reacts")
	check(provider.state.posts[0].reactions.size()==1,"reaction applied")
	provider.handle("POST","/v1/activity/react",{"id":id},bob)
	check(provider.state.posts[0].reactions.is_empty(),"reaction toggles without duplicates")
	check(provider.handle("POST","/v1/activity/posts",{"body":"Fake win","visibility":"public","kind":"pvp"},alice).code==403,"client cannot forge game milestones")
	check(not provider.record_activity("alice","pvp","Won"),"automatic sharing off by default")
	provider.handle("POST","/v1/activity/preferences",{"visibility":"friends","automatic":true},alice)
	for kind in ["achievement","pvp","rare_item","pet","guild","progression"]:
		check(provider.record_activity("alice",kind,"Trusted game event","Title","public"),"trusted activity "+kind)
	check(provider.handle("GET","/v1/activity/feed?filter=games",{},bob).body.activities.size()==6,"games filter")
	check(provider.handle("GET","/v1/activity/feed?filter=posts",{},bob).body.activities.size()==1,"posts filter")
	check(provider.handle("GET","/v1/activity/feed?filter=games",{},charlie).body.activities.is_empty(),"automatic events honor owner's privacy over caller")
	var photo=Image.create(8,8,false,Image.FORMAT_RGBA8); photo.fill(Color.RED)
	check(provider.handle("POST","/v1/activity/posts",{"body":"Screenshot","visibility":"public","image":Marshalls.raw_to_base64(photo.save_png_to_buffer())},alice).code==200,"PNG attachment persists")
	var image_id=str(provider.state.posts.back().id)
	check(provider.handle("GET","/v1/activity/image?id="+image_id,{},charlie).code==200,"public attachment readable")
	check(provider.handle("POST","/v1/activity/posts",{"body":"Invalid image","image":"not-an-image"},alice).code==400,"invalid attachment rejected")
	# Each screenshot lives in its own document; the feed only says that a post has one.
	var encoded=Marshalls.raw_to_base64(photo.save_png_to_buffer())
	var store_dir=directory.path_join("modules").path_join("activity-center")
	check(provider.handle("GET","/v1/activity/image?id="+image_id,{},charlie).body.image.data==encoded,"screenshot data comes back unchanged")
	check(FileAccess.file_exists(store_dir.path_join("img_"+image_id+".json")),"screenshot has its own document")
	check(inline_images(store_dir)==0,"feed document holds no picture data")
	check(provider.state.posts.all(func(p): return not p.has("image")),"posts in memory hold no picture data")
	check(provider.handle("GET","/v1/activity/feed?filter=all",{},charlie).body.activities.any(func(a): return a.id==image_id and a.has_image),"feed reports has_image")
	provider.handle("POST","/v1/activity/posts",{"body":"Doomed screenshot","visibility":"public","image":encoded},alice)
	var doomed_id=str(provider.state.posts.back().id)
	check(FileAccess.file_exists(store_dir.path_join("img_"+doomed_id+".json")),"second screenshot stored")
	check(provider.handle("POST","/v1/activity/delete",{"id":doomed_id},alice).code==200,"screenshot post deleted")
	check(not FileAccess.file_exists(store_dir.path_join("img_"+doomed_id+".json")),"deleting a post removes its screenshot document")
	check(provider.state.image_removals.is_empty(),"no screenshot removal left waiting")
	check(provider.handle("GET","/v1/activity/image?id="+doomed_id,{},alice).code==404,"deleted screenshot unavailable")
	var restored=load("res://modules/activity-center/server.gd").new()
	check(restored.initialize(directory),"module restarts")
	check(restored.state.posts.size()==provider.state.posts.size(),"posts survive restart")
	check(restored.state.preferences.alice.automatic,"preferences survive restart")
	check(restored.state.posts[0].comments[0].author=="bob","comment identity survives restart")
	check(restored.handle("GET","/v1/activity/image?id="+image_id,{},charlie).body.get("image",{}).get("data","")==encoded,"screenshot survives restart")
	# Only the newest MAX_IMAGES_KEPT screenshots stay; older documents are removed.
	var Activity=load("res://modules/activity-center/server.gd")
	var capped=Activity.new()
	check(capped.initialize(directory.path_join("cap")),"capped module initializes")
	var cap_dir=directory.path_join("cap").path_join("modules").path_join("activity-center")
	for i in range(Activity.MAX_IMAGES_KEPT+1):
		capped.handle("POST","/v1/activity/posts",{"body":"shot %d"%i,"visibility":"public","image":encoded},alice)
	var oldest=str(capped.state.posts[0].id)
	check(not capped.state.posts[0].has_image and not FileAccess.file_exists(cap_dir.path_join("img_"+oldest+".json")),"oldest screenshot dropped with its document")
	check(capped.state.posts.filter(func(p): return p.has_image).size()==Activity.MAX_IMAGES_KEPT,"newest screenshots kept")
	check(FileAccess.file_exists(cap_dir.path_join("img_"+str(capped.state.posts[1].id)+".json")),"kept screenshot documents remain")
	check(capped.handle("GET","/v1/activity/image?id="+oldest,{},alice).code==404,"dropped screenshot unavailable")
	# A feed saved before screenshots had their own documents is migrated on start.
	var legacy_id="0123456789abcdef0123456789abcdef"
	var legacy={"version":1,"preferences":{},"posts":[
		{"id":legacy_id,"author":"alice","kind":"post","body":"Old","title":"","visibility":"public","created_at":1.0,"comments":[],"reactions":[],"has_image":true,"image":encoded},
		{"id":"fedcba9876543210fedcba9876543210","author":"alice","kind":"post","body":"Dropped","title":"","visibility":"public","created_at":2.0,"comments":[],"reactions":[],"has_image":false,"image":""}]}
	var legacy_dir=directory.path_join("legacy").path_join("modules").path_join("activity-center")
	DirAccess.make_dir_recursive_absolute(legacy_dir)
	var legacy_file=FileAccess.open(legacy_dir.path_join("feed.json"),FileAccess.WRITE); legacy_file.store_string(JSON.stringify(legacy)); legacy_file.close()
	# A directory where the screenshot's temporary file would go makes that write fail.
	var blocker=legacy_dir.path_join("img_"+legacy_id+".json.tmp")
	DirAccess.make_dir_recursive_absolute(blocker)
	check(not Activity.new().initialize(directory.path_join("legacy")),"migration that cannot write a screenshot does not start")
	check(inline_images(legacy_dir)==1,"failed migration keeps the inline screenshot")
	DirAccess.remove_absolute(blocker)
	var migrated=Activity.new()
	check(migrated.initialize(directory.path_join("legacy")),"older feed with inline screenshots opens")
	check(inline_images(legacy_dir)==0,"migration saves a feed without picture data")
	check(migrated.state.posts.all(func(p): return not p.has("image")),"no inline image fields remain")
	check(migrated.handle("GET","/v1/activity/image?id="+legacy_id,{},alice).body.get("image",{}).get("data","")==encoded,"migrated screenshot served from its own document")
	check(migrated.state.posts.size()==2 and not migrated.state.posts[1].has_image,"posts without a screenshot stay without one")
	check(Activity.new().initialize(directory.path_join("legacy")),"migrated feed opens again")
	if failures==0: print("PASS: persistent activities, four filters, privacy, comments, reactions, PNG media in their own documents, screenshot cap and removal, inline screenshot migration and trusted milestone boundary")
	quit(0 if failures==0 else 1)

func check(condition:bool,message:String):
	if not condition: failures+=1; printerr("FAIL: "+message)

## How many posts in the saved feed document still carry an inline "image" field.
func inline_images(folder:String) -> int:
	var parsed=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("feed.json")))
	if not parsed is Dictionary: return -1
	return parsed.posts.filter(func(p): return p.has("image")).size()
