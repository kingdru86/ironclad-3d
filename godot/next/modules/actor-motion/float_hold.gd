extends SkeletonModifier3D
## Holds a casting focus (orb, tome) the way a caster does: after each animation step it bends the
## left arm out in front, turns the palm up, and floats the item a hand's width above the palm,
## bobbing gently. Directions come from the rig itself (shoulders, head and hips), so any humanoid
## with the bones below works; one missing bone and it does nothing.

## Arm bones from the shoulder out, and the bones used to read the hand's palm.
const SHOULDER := "LArm"
const ELBOW := "LElbow"
const HAND := "LHand"
const MIDDLE := "LFinger2A"
const INDEX := "LFinger1A"
const PINKY := "LFinger4A"
## How far above the palm the item floats and how far ahead of it (metres), how far it bobs and
## how fast an orb turns.
const LIFT_M := 0.16
const READ_LIFT_M := 0.11
const AHEAD_M := 0.05
const BOB_M := 0.025
const BOB_HZ := 0.5
const SPIN_TURNS_PER_S := 0.15
## Upper arm: down and a little forward and out. Forearm: straight ahead, slightly out and up.
const UPPER_ARM := Vector3(0.2, -0.8, 0.5)
const FOREARM := Vector3(0.12, 0.1, 1.0)
## Which side of the hand the palm is on, as the rig's index-to-pinky winding gives it.
const PALM_SIGN := 1.0

## The floating item: placed in the skeleton's space each step.
var item: Node3D
## True for a tome: it tilts toward the caster like an open page instead of spinning.
var reading := false
## Bone name -> index in the skeleton.
var _bones := {}
## The left hand's finger bones, straightened from the animation's fist to an open hand.
var _fingers: Array[int] = []
## The rig's own left (x), up (y) and forward (z), read from its rest pose.
var _axes := Basis.IDENTITY


## Reads the bones and the rig's directions. False when the rig lacks one of the bones.
func setup(skeleton: Skeleton3D) -> bool:
	_bones.clear()
	for bone_name: String in [SHOULDER, ELBOW, HAND, MIDDLE, INDEX, PINKY, "LClavicle", "RClavicle", "Head", "Pelvis"]:
		var index := skeleton.find_bone(bone_name)
		if index < 0:
			_bones.clear()
			return false
		_bones[bone_name] = index
	var rest := func(bone_name: String) -> Vector3: return skeleton.get_bone_global_rest(_bones[bone_name]).origin
	var up: Vector3 = (rest.call("Head") - rest.call("Pelvis")).normalized()
	var left: Vector3 = (rest.call("LClavicle") - rest.call("RClavicle")).normalized()
	var forward := left.cross(up).normalized()
	# A rig whose bones overlap has no sensible directions: hold nothing rather than twist it.
	if forward.length_squared() < 0.5:
		_bones.clear()
		return false
	_axes = Basis(left, up, forward)
	_fingers.clear()
	for index in skeleton.get_bone_count():
		if skeleton.get_bone_name(index).begins_with("LFinger"):
			_fingers.append(index)
	return true


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _bones.is_empty():
		return
	_aim(skeleton, SHOULDER, ELBOW, _axes * UPPER_ARM)
	var forearm := (_axes * FOREARM).normalized()
	_aim(skeleton, ELBOW, HAND, forearm)
	_aim(skeleton, HAND, MIDDLE, forearm)
	_palm_up(skeleton, forearm)
	for finger in _fingers:
		skeleton.set_bone_pose_rotation(finger, skeleton.get_bone_rest(finger).basis.get_rotation_quaternion())
	if is_instance_valid(item):
		_place_item(skeleton)


## Turns `bone_name` so the line to `child_name` points along `direction` (skeleton space).
func _aim(skeleton: Skeleton3D, bone_name: String, child_name: String, direction: Vector3) -> void:
	var pose := skeleton.get_bone_global_pose(_bones[bone_name])
	var now := skeleton.get_bone_global_pose(_bones[child_name]).origin - pose.origin
	if now.length_squared() < 1e-8:
		return
	pose.basis = Basis(Quaternion(now.normalized(), direction.normalized())) * pose.basis
	skeleton.set_bone_global_pose(_bones[bone_name], pose)


## Rolls the hand about the forearm until the palm faces up.
func _palm_up(skeleton: Skeleton3D, forearm: Vector3) -> void:
	var palm := _palm_normal(skeleton)
	var up := _axes.y
	var have := (palm - forearm * palm.dot(forearm)).normalized()
	var want := (up - forearm * up.dot(forearm)).normalized()
	if have.length_squared() < 0.5 or want.length_squared() < 0.5:
		return
	var angle := have.signed_angle_to(want, forearm)
	var pose := skeleton.get_bone_global_pose(_bones[HAND])
	pose.basis = Basis(forearm, angle) * pose.basis
	skeleton.set_bone_global_pose(_bones[HAND], pose)


func _palm_normal(skeleton: Skeleton3D) -> Vector3:
	var hand := skeleton.get_bone_global_pose(_bones[HAND]).origin
	var index := skeleton.get_bone_global_pose(_bones[INDEX]).origin - hand
	var pinky := skeleton.get_bone_global_pose(_bones[PINKY]).origin - hand
	return (index.cross(pinky) * PALM_SIGN).normalized()


## Floats the item above the middle of the palm: a tome tilted open toward the face, an orb turning.
func _place_item(skeleton: Skeleton3D) -> void:
	var hand := skeleton.get_bone_global_pose(_bones[HAND]).origin
	var middle := skeleton.get_bone_global_pose(_bones[MIDDLE]).origin
	var seconds := Time.get_ticks_msec() / 1000.0
	var lift := (READ_LIFT_M if reading else LIFT_M) + BOB_M * sin(seconds * TAU * BOB_HZ)
	# A tome's page (+Z in the file) turns to the caster, then tips back to face their eyes.
	var facing := Basis(_axes.x, PI * 0.35) * Basis(_axes.y, PI) * _axes if reading \
			else Basis(_axes.y, seconds * TAU * SPIN_TURNS_PER_S) * _axes
	item.transform = Transform3D(facing, (hand + middle) * 0.5 + _axes.y * lift + _axes.z * AHEAD_M)
