extends SkeletonModifier3D
## Holds a two-handed staff or polearm with both hands, the way a fighter carries one at the
## ready: the right hand low in front of the hip, the left hand higher up the shaft, the shaft
## slanting up and across the body. After each animation step both arms are bent onto the shaft
## with a two-bone reach (shoulder, elbow, hand) and the item is placed through both hands, in the
## rig's own directions (shoulders, head and hips), so walking never tips it. One missing bone and
## it does nothing.

## Where the lower (right) hand sits, from the middle of the shoulders, in metres along the rig's
## left (x), up (y) and forward (z): in front of the right hip.
const LOW_HAND := Vector3(-0.16, -0.5, 0.32)
## The shaft's slant: up, a little forward, and across toward the left shoulder.
const SHAFT := Vector3(0.34, 0.88, 0.2)
## How far up the shaft the left hand holds (metres from the right hand).
const HAND_GAP := 0.42
## Which way elbows bend: down, back and out to each side.
const ELBOW_POLE := Vector3(0.7, -0.6, -0.4)

## The item: its grip at the file's origin, its length along +Y.
var item: Node3D
## Where the right and left hands ended up on the last step (skeleton space). The skeleton puts
## its animated pose back after drawing, so this is how the result can be read afterwards.
var hands: Array = [Vector3.ZERO, Vector3.ZERO]
var _bones := {}
var _lengths := {}
## The rig's own left (x), up (y) and forward (z), read from its rest pose.
var _axes := Basis.IDENTITY


## Reads the arm bones of both sides and the rig's directions. False when a bone is missing.
func setup(skeleton: Skeleton3D) -> bool:
	_bones.clear()
	for bone_name: String in ["LArm", "LElbow", "LHand", "LFinger2A", "RArm", "RElbow", "RHand", "RFinger2A",
			"LClavicle", "RClavicle", "Head", "Pelvis"]:
		var index := skeleton.find_bone(bone_name)
		if index < 0:
			_bones.clear()
			return false
		_bones[bone_name] = index
	var rest := func(bone_name: String) -> Vector3: return skeleton.get_bone_global_rest(_bones[bone_name]).origin
	var up: Vector3 = (rest.call("Head") - rest.call("Pelvis")).normalized()
	var left: Vector3 = (rest.call("LClavicle") - rest.call("RClavicle")).normalized()
	var forward := left.cross(up).normalized()
	if forward.length_squared() < 0.5:
		_bones.clear()
		return false
	_axes = Basis(left, up, forward)
	for side: String in ["L", "R"]:
		_lengths[side] = Vector2((rest.call(side + "Elbow") - rest.call(side + "Arm")).length(),
				(rest.call(side + "Hand") - rest.call(side + "Elbow")).length())
	return true


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _bones.is_empty():
		return
	var shoulders := (skeleton.get_bone_global_pose(_bones["LArm"]).origin + skeleton.get_bone_global_pose(_bones["RArm"]).origin) * 0.5
	var low := shoulders + _axes * LOW_HAND
	var shaft := (_axes * SHAFT).normalized()
	var high := low + shaft * HAND_GAP
	_reach(skeleton, "R", low, Vector3(-ELBOW_POLE.x, ELBOW_POLE.y, ELBOW_POLE.z))
	_reach(skeleton, "L", high, ELBOW_POLE)
	hands = [skeleton.get_bone_global_pose(_bones["RHand"]).origin, skeleton.get_bone_global_pose(_bones["LHand"]).origin]
	if is_instance_valid(item):
		# +Y along the shaft; the item's front (+Z) toward the rig's forward, kept square to it.
		var side := shaft.cross(_axes.z).normalized()
		var front := side.cross(shaft).normalized()
		item.transform = Transform3D(Basis(side, shaft, front), low)


## Bends one arm so its hand reaches `target`, the elbow bending toward `pole` (rig directions).
func _reach(skeleton: Skeleton3D, side: String, target: Vector3, pole: Vector3) -> void:
	var shoulder := skeleton.get_bone_global_pose(_bones[side + "Arm"]).origin
	var upper: float = _lengths[side].x
	var lower: float = _lengths[side].y
	var to_target := target - shoulder
	var reach := clampf(to_target.length(), 0.01, upper + lower - 0.001)
	var along := to_target.normalized()
	var bend := (_axes * pole)
	bend = (bend - along * bend.dot(along)).normalized()
	var cos_shoulder := clampf((upper * upper + reach * reach - lower * lower) / (2.0 * upper * reach), -1.0, 1.0)
	var elbow := shoulder + (along * cos_shoulder + bend * sqrt(1.0 - cos_shoulder * cos_shoulder)) * upper
	_aim(skeleton, side + "Arm", side + "Elbow", elbow - shoulder)
	_aim(skeleton, side + "Elbow", side + "Hand", shoulder + along * reach - elbow)
	_aim(skeleton, side + "Hand", side + "Finger2A", (_axes.z - _axes.y * 0.3).normalized())


## Turns `bone_name` so the line to `child_name` points along `direction` (skeleton space).
func _aim(skeleton: Skeleton3D, bone_name: String, child_name: String, direction: Vector3) -> void:
	var pose := skeleton.get_bone_global_pose(_bones[bone_name])
	var now := skeleton.get_bone_global_pose(_bones[child_name]).origin - pose.origin
	if now.length_squared() < 1e-8 or direction.length_squared() < 1e-8:
		return
	pose.basis = Basis(Quaternion(now.normalized(), direction.normalized())) * pose.basis
	skeleton.set_bone_global_pose(_bones[bone_name], pose)
