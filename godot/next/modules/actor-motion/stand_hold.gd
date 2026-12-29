extends SkeletonModifier3D
## Carries a long item standing straight up in the closed hand, the way an archer walks with a bow
## or a mage with a staff: gripped at the file's origin beside the body, whatever the arm is doing.
## After each animation step the item is placed at the palm and turned upright in the rig's own
## directions (shoulders, head and hips), so swinging arms never tip it over. A bow's string (+Z in
## its file) faces the body. One missing bone and it does nothing.

## How far the item leans forward at the top (radians), so it reads as carried, not planted.
const LEAN := 0.12

## The item: its grip at the file's origin, its length along +Y, its back side toward +Z.
var item: Node3D
var _hand := -1
var _middle := -1
## The rig's own left (x), up (y) and forward (z), read from its rest pose.
var _axes := Basis.IDENTITY


## Reads the bones for `side` ("L" or "R") and the rig's directions. False when a bone is missing.
func setup(skeleton: Skeleton3D, side: String) -> bool:
	var bones := {}
	for bone_name: String in [side + "Hand", side + "Finger2A", "LClavicle", "RClavicle", "Head", "Pelvis"]:
		var index := skeleton.find_bone(bone_name)
		if index < 0:
			return false
		bones[bone_name] = index
	var rest := func(bone_name: String) -> Vector3: return skeleton.get_bone_global_rest(bones[bone_name]).origin
	var up: Vector3 = (rest.call("Head") - rest.call("Pelvis")).normalized()
	var left: Vector3 = (rest.call("LClavicle") - rest.call("RClavicle")).normalized()
	var forward := left.cross(up).normalized()
	if forward.length_squared() < 0.5:
		return false
	_axes = Basis(left, up, forward)
	_hand = bones[side + "Hand"]
	_middle = bones[side + "Finger2A"]
	return true


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _hand < 0 or not is_instance_valid(item):
		return
	var palm := (skeleton.get_bone_global_pose(_hand).origin + skeleton.get_bone_global_pose(_middle).origin) * 0.5
	# Turned half round so the string (+Z) faces the body, then the top tipped a little forward.
	var facing := Basis(_axes.x, LEAN) * Basis(_axes.y, PI) * _axes
	item.transform = Transform3D(facing, palm)
