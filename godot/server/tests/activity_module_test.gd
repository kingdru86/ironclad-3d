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
	# Milestones published by game modules ("activity.milestone") go through the same rules.
	var before_milestones:int=provider.state.posts.size()
	provider._on_milestone("activity.milestone",{"user":"alice","kind":"guild","title":"Founded Forge","text":"Aria founded the guild Forge."})
	check(provider.state.posts.size()==before_milestones+1 and provider.state.posts.back().title=="Founded Forge","a published milestone is recorded for a player who shares them")
	provider._on_milestone("activity.milestone",{"user":"bob","kind":"progression","title":"Reached level 10","text":"x"})
	provider._on_milestone("activity.milestone",{"user":"alice","kind":"post","title":"Fake","text":"x"})
	provider._on_milestone("activity.milestone",{"user":"alice","kind":"announcement","title":"Fake","text":"x"})
	provider._on_milestone("activity.milestone",{"user":"alice","kind":"guild","title":"Bad\u202e","text":"x"})
	provider._on_milestone("activity.milestone",{"kind":"guild","title":"No one","text":"x"})
	check(provider.state.posts.size()==before_milestones+1,"milestones from players who do not share, posts, announcements, bad text and no user are ignored")
	provider.state.posts.pop_back()
	var photo=Image.create(8,8,false,Image.FORMAT_RGBA8); photo.fill(Color.RED)
	check(provider.handle("POST","/v1/activity/posts",{"body":"Screenshot","visibility":"public","image":Marshalls.raw_to_base64(photo.save_png_to_buffer())},alice).code==200,"PNG attachment persists")
	var image_id=str(provider.state.posts.back().id)
	check(provider.handle("GET","/v1/activity/image?id="+image_id,{},charlie).code==200,"public attachment readable")
	check(provider.handle("POST","/v1/activity/posts",{"body":"Invalid image","image":"not-an-image"},alice).code==400,"invalid attachment rejected")
	var restored=load("res://modules/activity-center/server.gd").new()
	check(restored.initialize(directory),"module restarts")
	check(restored.state.posts.size()==provider.state.posts.size(),"posts survive restart")
	check(restored.state.preferences.alice.automatic,"preferences survive restart")
	check(restored.state.posts[0].comments[0].author=="bob","comment identity survives restart")
	_phase_two(provider,alice,bob,charlie)
	if failures==0: print("PASS: persistent activities, four filters, privacy, comments, reactions, PNG media, trusted milestone boundary, Only me, shares, announcements and pins, per-kind sharing, card details")
	quit(0 if failures==0 else 1)

func check(condition:bool,message:String):
	if not condition: failures+=1; printerr("FAIL: "+message)


## Only me, sharing, staff announcements and pins, per-kind sharing and milestone card details.
func _phase_two(provider,alice,bob,charlie):
	var feed=func(viewer): return provider.handle("GET","/v1/activity/feed?filter=all",{},viewer).body.activities
	check(provider.handle("POST","/v1/activity/posts",{"body":"Note to self","visibility":"private"},alice).code==200,"Only me posts are allowed")
	var note=str(provider.state.posts.back().id)
	check(feed.call(alice).any(func(p): return p.id==note) and not feed.call(bob).any(func(p): return p.id==note),"Only me posts are seen by their author alone, not even friends")
	check(provider.handle("POST","/v1/activity/react",{"id":note},bob).code==404,"nobody else can react to an Only me post")
	check(provider.handle("POST","/v1/activity/share",{"id":note},alice).code==400,"Only me posts cannot be shared")
	check(provider.handle("POST","/v1/activity/posts",{"body":"Raid tonight","visibility":"public"},alice).code==200,"a public post")
	var raid=str(provider.state.posts.back().id)
	check(provider.handle("POST","/v1/activity/share",{"id":raid,"body":"Join us","visibility":"public"},charlie).code==200,"anyone who can see a post can share it")
	var shared=provider.state.posts.back()
	check(shared.kind=="share" and shared.author=="charlie" and shared.shared.author=="alice" and shared.shared.body=="Raid tonight" and shared.body=="Join us","a share copies the original's author and words")
	check(provider.handle("POST","/v1/activity/share",{"id":str(shared.id)},bob).code==400,"shares of shares are refused")
	provider.handle("POST","/v1/activity/edit",{"id":raid,"body":"Raid at nine"},alice)
	var shown_share=func(): return feed.call(bob).filter(func(p): return p.id==shared.id)[0]
	check(shown_share.call().shared.body=="Raid at nine","a share shows the original as edited")
	check(provider.handle("POST","/v1/activity/share",{"id":"nope"},bob).code==404,"unknown posts cannot be shared")
	check(provider.handle("POST","/v1/activity/share",{"id":raid,"visibility":"everyone"},bob).code==400,"bad share visibility is refused")
	provider.handle("POST","/v1/activity/posts",{"body":"Gone soon","visibility":"public"},alice)
	var gone=str(provider.state.posts.back().id)
	provider.handle("POST","/v1/activity/share",{"id":gone},charlie)
	var share_of_gone=str(provider.state.posts.back().id)
	provider.handle("POST","/v1/activity/delete",{"id":gone},alice)
	check(feed.call(charlie).filter(func(p): return p.id==share_of_gone)[0].shared=={"removed":true},"a share of a deleted post no longer shows it")
	check(provider.handle("POST","/v1/activity/announce",{"title":"Patch","body":"x"},alice).code==403,"players cannot post announcements")
	var staff={"viewer":"staffer","friends":[],"permissions":["content.moderate"]}
	check(provider.handle("POST","/v1/activity/announce",{"title":"Server maintenance","body":"Friday 2am","pinned":true},staff).code==200,"staff post a pinned announcement")
	var notice=provider.state.posts.back()
	check(notice.official and notice.pinned and notice.visibility=="public","announcements are official, pinned and public")
	check(feed.call(charlie)[0].id==notice.id,"pinned announcements come first in everyone's feed")
	for i in 2: provider.handle("POST","/v1/activity/announce",{"title":"News %d" % i,"body":"","pinned":true},staff)
	check(provider.handle("POST","/v1/activity/announce",{"title":"Too many","body":"","pinned":true},staff).code==409,"at most three pinned announcements")
	check(provider.handle("POST","/v1/activity/pin",{"id":str(notice.id),"pinned":false},staff).code==200 and not notice.pinned,"staff unpin")
	check(provider.handle("POST","/v1/activity/pin",{"id":str(notice.id),"pinned":true},bob).code==403,"players cannot pin")
	check(provider.handle("POST","/v1/activity/pin",{"id":raid,"pinned":true},staff).code==400,"only announcements can be pinned")
	check(provider.handle("POST","/v1/activity/announce",{"title":"","body":"x"},staff).code==400 and provider.handle("POST","/v1/activity/announce",{"title":"Bad\u202e","body":""},staff).code==400,"announcements need a clean title")
	# Highlights: the week's most-liked posts the viewer may see.
	provider.handle("POST","/v1/activity/react",{"id":raid},bob)
	provider.handle("POST","/v1/activity/react",{"id":raid},charlie)
	provider.handle("POST","/v1/activity/react",{"id":note},alice)
	var lights=provider.handle("GET","/v1/activity/highlights",{},bob).body.highlights
	check(lights.size()>=1 and lights[0].id==raid and lights[0].likes==2 and not lights.any(func(p): return p.id==note),"highlights: most liked first, never posts the viewer may not see")
	# Per-kind sharing: alice shares milestones but not PvP.
	check(provider.handle("POST","/v1/activity/preferences",{"visibility":"public","automatic":true,"kinds":{"pvp":false}},alice).code==200,"sharing can be switched per kind")
	check(not provider.record_activity("alice","pvp","Won a duel"),"a kind switched off is not shared")
	check(provider.record_activity("alice","rare_item","Found a Mythic blade","Found Astral Sword","friends",{"item":{"name":"Astral Sword","rarity":"mythic","color":"#da7cff","kind":"sword","extra":"x"},"guild":"Iron Wolves","opponent":"bad\u0007"}),"other kinds still are")
	var found=provider.state.posts.back()
	check(found.item=={"name":"Astral Sword","rarity":"mythic","color":"#da7cff","kind":"sword"} and found.guild=="Iron Wolves" and not found.has("opponent") and found.visibility=="public","clean card details are kept (item, guild), bad ones dropped, the owner's visibility applies")
	check(provider.handle("POST","/v1/activity/preferences",{"visibility":"public","automatic":true,"kinds":{"dance":true}},alice).code==400 and provider.handle("POST","/v1/activity/preferences",{"visibility":"public","automatic":true,"kinds":{"pvp":"no"}},alice).code==400,"unknown kinds and bad values are refused")
	check(provider.handle("POST","/v1/activity/preferences",{"visibility":"private","automatic":true},alice).body.preferences.kinds.pvp==false,"saving without kinds keeps the per-kind choices")
