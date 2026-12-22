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
	assert(find_button(app,"GAMES")==null)
	assert(find_button(app,"Browse games")==null)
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
