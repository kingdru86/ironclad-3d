extends SkeletonModifier3D
## Shrinks the player model's own built-in blade to nothing after each animation step, while
## the actor holds an item of its own (see actor.hold in provider.gd).

func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var bone := skeleton.find_bone("Blade")
	if bone >= 0:
		skeleton.set_bone_pose_scale(bone, Vector3(0.001, 0.001, 0.001))
