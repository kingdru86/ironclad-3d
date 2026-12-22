extends SceneTree

const SocialServiceType=preload("res://scripts/social_service.gd")

func _initialize():
	var social=SocialServiceType.new()
	# Explicit isolated compatibility fixtures, never production friends/posts.
	social.friends=["Mara","Damon","Alex"]
	social.posts=[{"author":"Mara","body":"Supply run","visibility":"friends","age":"now","kind":"player"},{"author":"Community","body":"Announcement","visibility":"public","age":"now","kind":"community"}]
	assert(social.get_feed("friends").size()==1)
	assert(social.get_feed("public").size()==2)
	assert(social.create_post("Survivor-01","Public field report","public").ok)
	assert(social.get_feed("public").size()==3)
	assert(not social.create_post("Survivor-01","","friends").ok)
	assert(social.my_games.is_empty())
	assert(social.add_game("ironclad-new-world").ok)
	assert(social.has_game("ironclad-new-world"))
	social.remove_game("ironclad-new-world")
	assert(not social.has_game("ironclad-new-world"))
	assert(social.add_friend("Nova").ok)
	assert(not social.add_friend("Nova").ok)
	assert("Nova" not in social.friends)
	assert(social.receive_friend_request("Riley").ok)
	var incoming_id=""
	for request in social.friend_requests:
		if request.direction=="incoming": incoming_id=request.id
	assert(social.accept_friend_request(incoming_id).ok)
	assert("Riley" in social.friends)
	assert(social.receive_friend_request("Refuser").ok)
	var refuse_id=""
	for request in social.friend_requests:
		if request.from=="Refuser": refuse_id=request.id
	assert(social.decline_friend_request(refuse_id).ok)
	assert("Refuser" not in social.friends)
	assert(social.send_message("Riley","Meet at Foundry City.").ok)
	assert(social.messages.size()==1)
	assert(social.set_presence("online").ok)
	assert(social.presence_text("You")=="Online")
	assert(social.set_presence("in_game","Ironclad New World").ok)
	assert(social.presence_text("You")=="In game • Ironclad New World")
	assert(not social.set_presence("in_game","Other Game").ok)
	assert(social.set_presence("offline").ok)
	assert(social.presence_text("You")=="Offline")
	assert(social.set_friend_presence("Damon","in_game","Ironclad New World").ok)
	print("Social feed visibility contract OK")
	quit()
