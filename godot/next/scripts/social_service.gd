class_name SocialService
extends RefCounted

signal party_changed(members: Array)
signal chat_received(channel: String, message: String)
signal feed_changed(posts: Array)
signal friend_request_changed(requests: Array)
signal friendship_changed(first_player:String, second_player:String)
signal presence_changed(player_id:String, state:String, game_name:String)

var party: Array = []
var posts: Array = [
	{"author":"Mara","body":"Looking for two players for a Millbrook Haven supply run. Add me as a friend to join.","visibility":"friends","age":"18m","kind":"player"},
	{"author":"Ironclad Community","body":"New crafting stations and the Sharktooth Island sector map are now available for testing.","visibility":"public","age":"1h","kind":"community"}
]
var friends:Array=["Mara","Damon","Alex"]
var friend_requests:Array=[]
var my_games:Array=[]
var messages:Array=[]
var profile:Dictionary={"status":"Online","bio":"Survivor of Sharktooth Island."}
var presence:Dictionary={
	"Mara":{"state":"online","game":""},
	"Damon":{"state":"in_game","game":"Ironclad New World"},
	"Alex":{"state":"offline","game":""}
}
var profiles:Dictionary={
	"Mara":{"username":"Mara","user_id":"101-4827","bio":"Supply runner and scout."},
	"Damon":{"username":"Damon","user_id":"101-5931","bio":"Foundry City crafter."},
	"Alex":{"username":"Alex","user_id":"101-7042","bio":"Wilderness explorer."}
}

func set_presence(state:String, game_name:String="") -> Dictionary:
	if state not in ["online","in_game","offline"]: return {"ok":false,"message":"Invalid presence state."}
	if state=="in_game" and game_name not in ["Ironclad New World"]: return {"ok":false,"message":"Only registered Ironclad games can be shown."}
	presence["You"]={"state":state,"game":game_name if state=="in_game" else ""}
	profile["status"]="In-game: "+game_name if state=="in_game" else state.capitalize()
	presence_changed.emit("You",state,presence["You"].game)
	return {"ok":true,"message":"Presence updated."}

func set_friend_presence(player_id:String, state:String, game_name:String="") -> Dictionary:
	if player_id not in friends: return {"ok":false,"message":"Player is not on your friend list."}
	if state not in ["online","in_game","offline"]: return {"ok":false,"message":"Invalid presence state."}
	if state=="in_game" and game_name not in ["Ironclad New World"]: return {"ok":false,"message":"Only registered Ironclad games can be shown."}
	presence[player_id]={"state":state,"game":game_name if state=="in_game" else ""}
	presence_changed.emit(player_id,state,presence[player_id].game)
	return {"ok":true,"message":"Presence updated."}

func get_presence(player_id:String) -> Dictionary:
	return presence.get(player_id,{"state":"offline","game":""}).duplicate(true)

func get_profile(player_id:String) -> Dictionary:
	return profiles.get(player_id,{"username":player_id,"user_id":"","bio":"No public profile is available yet."}).duplicate(true)

func presence_text(player_id:String) -> String:
	var value=get_presence(player_id)
	if value.state=="in_game": return "In-game • "+str(value.game)
	return str(value.state).capitalize()

func add_game(game_id:String) -> Dictionary:
	if game_id.strip_edges().is_empty(): return {"ok":false,"message":"Invalid game."}
	if game_id not in my_games: my_games.append(game_id)
	return {"ok":true,"message":"Game added to your shelf."}

func remove_game(game_id:String) -> void:
	my_games.erase(game_id)

func has_game(game_id:String) -> bool:
	return game_id in my_games

func add_friend(player_id:String) -> Dictionary:
	return send_friend_request(player_id)

func send_friend_request(player_id:String) -> Dictionary:
	player_id=player_id.strip_edges()
	if player_id.is_empty(): return {"ok":false,"message":"Enter a player name or User ID."}
	if player_id in friends: return {"ok":false,"message":"That player is already your friend."}
	for request in friend_requests:
		if request.target==player_id and request.direction=="outgoing" and request.status=="pending": return {"ok":false,"message":"Friend request already pending."}
	var request={"id":"fr_%s" % str(Time.get_ticks_usec()),"from":"You","target":player_id,"direction":"outgoing","status":"pending"}
	friend_requests.append(request); friend_request_changed.emit(friend_requests)
	return {"ok":true,"message":"Friend request sent. They must accept it before you become friends."}

func receive_friend_request(requester_id:String) -> Dictionary:
	requester_id=requester_id.strip_edges()
	if requester_id.is_empty() or requester_id in friends: return {"ok":false,"message":"Invalid or existing friend."}
	var request={"id":"fr_%s" % str(Time.get_ticks_usec()),"from":requester_id,"target":"You","direction":"incoming","status":"pending"}
	friend_requests.append(request); friend_request_changed.emit(friend_requests)
	return {"ok":true,"message":"Friend request received."}

func accept_friend_request(request_id:String) -> Dictionary:
	for request in friend_requests:
		if request.id==request_id and request.direction=="incoming" and request.status=="pending":
			request.status="accepted"
			if request.from not in friends: friends.append(request.from)
			if not presence.has(request.from): presence[request.from]={"state":"online","game":""}
			friend_requests.erase(request); friend_request_changed.emit(friend_requests)
			friendship_changed.emit("You",request.from)
			return {"ok":true,"message":"Friend request accepted. You are now friends."}
	return {"ok":false,"message":"Friend request is no longer available."}

func decline_friend_request(request_id:String) -> Dictionary:
	for request in friend_requests:
		if request.id==request_id and request.direction=="incoming" and request.status=="pending":
			friend_requests.erase(request); friend_request_changed.emit(friend_requests)
			return {"ok":true,"message":"Friend request declined."}
	return {"ok":false,"message":"Friend request is no longer available."}

func send_message(player_id:String, body:String) -> Dictionary:
	body=body.strip_edges()
	if player_id.strip_edges().is_empty() or body.is_empty(): return {"ok":false,"message":"Choose a friend and write a message."}
	messages.append({"from":"You","to":player_id,"body":body,"age":"now"})
	chat_received.emit("private",body)
	return {"ok":true,"message":"Message sent."}

func update_profile(status:String, bio:String) -> Dictionary:
	status=status.strip_edges(); bio=bio.strip_edges()
	if status.is_empty(): return {"ok":false,"message":"Status cannot be empty."}
	profile={"status":status,"bio":bio}
	return {"ok":true,"message":"Profile updated."}

func create_post(author:String, body:String, visibility:String = "friends") -> Dictionary:
	body=body.strip_edges()
	if body.is_empty():
		return {"ok":false,"message":"Write something before posting."}
	if visibility not in ["friends","public"]:
		return {"ok":false,"message":"Choose Friends or Public visibility."}
	posts.push_front({"author":author,"body":body,"visibility":visibility,"age":"now","kind":"player"})
	feed_changed.emit(posts)
	return {"ok":true,"message":"Posted to %s." % visibility}

func get_feed(visibility:String = "friends") -> Array:
	if visibility=="public":
		return posts.duplicate(true)
	return posts.filter(func(post): return post.visibility=="friends" and (post.author in friends or post.author=="Survivor-01"))

func invite(player_id: String) -> void:
	if player_id not in party:
		party.append(player_id)
		party_changed.emit(party)

func leave_party(player_id: String) -> void:
	party.erase(player_id)
	party_changed.emit(party)

func send_chat(channel: String, message: String) -> void:
	chat_received.emit(channel,message)
