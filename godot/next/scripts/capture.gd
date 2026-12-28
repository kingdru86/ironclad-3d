extends SceneTree
## Development tool: loads the main scene and saves a screenshot.

func _initialize():
	call_deferred("capture")

func capture():
	var game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("/workspace/shared/new-world-title.png")
	game.show_game()
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("/workspace/shared/new-world-game.png")
	quit()
