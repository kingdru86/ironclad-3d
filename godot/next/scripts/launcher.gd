extends Node
## The first scene the game opens. It mounts the installed content update (if any) before
## anything else is loaded, then switches to the real main scene, so the updated scripts
## and scenes are the ones that run. See update_service.gd for the rollback rule.

const UpdateServiceType = preload("res://scripts/update_service.gd")


## Mounts the installed pack, then opens the main scene on the next frame.
func _ready() -> void:
	UpdateServiceType.mount_installed_pack()
	get_tree().change_scene_to_file.call_deferred(UpdateServiceType.MAIN_SCENE)
