extends SceneTree

const BootstrapType=preload("res://scripts/bootstrap.gd")

func _initialize():
	var app=BootstrapType.new()
	app.name="SocialLayoutApp"
	root.add_child(app)
	call_deferred("_verify")

func _verify():
	await process_frame
	get_root().get_node("SocialLayoutApp").show_home()
	await process_frame
	var app=get_root().get_node("SocialLayoutApp")
	assert(app.screen==app.Screen.HOME)
	var games=find_button(app,"GAMES")
	assert(games!=null)
	games.emit_signal("pressed")
	await process_frame
	assert(app.screen==app.Screen.GAME_SELECT)
	var add_game=find_button(app,"ADD TO MY GAMES")
	assert(add_game!=null)
	add_game.emit_signal("pressed")
	await process_frame
	assert(app.social.has_game("ironclad-new-world"))
	print("Social three-column layout contract OK")
	quit()

func find_button(node:Node, label:String):
	if node is Button and (node.text==label or node.get_meta("route","")==label):
		return node
	for child in node.get_children():
		var found=find_button(child,label)
		if found!=null:
			return found
	return null
