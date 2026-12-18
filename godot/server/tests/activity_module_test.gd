extends SceneTree
var failures:=0

func _initialize():
	var directory=OS.get_environment("AUTH_TEST_DIR")
	if directory.is_empty(): printerr("AUTH_TEST_DIR required"); quit(1); return
	var provider=load("res://modules/activity-center/server.gd").new()
	check(provider.initialize(directory),"module initializes")
	attach_parts(provider)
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
	var restored=load("res://modules/activity-center/server.gd").new()
	check(restored.initialize(directory),"module restarts")
	attach_parts(restored)
	check(restored.state.posts.size()==provider.state.posts.size(),"posts survive restart")
	check(restored.state.preferences.alice.automatic,"preferences survive restart")
	check(restored.state.posts[0].comments[0].author=="bob","comment identity survives restart")
	if failures==0: print("PASS: persistent activities, four filters, privacy, comments, reactions, PNG media and trusted milestone boundary")
	quit(0 if failures==0 else 1)

func check(condition:bool,message:String):
	if not condition: failures+=1; printerr("FAIL: "+message)

## The posts, comments-and-reactions and filters parts, attached as the module host would.
func attach_parts(feed):
	for part in ["posts","comments","filters"]:
		feed.register_part("activity-"+part,load("res://modules/activity-center/%s/server.gd"%part).new())
