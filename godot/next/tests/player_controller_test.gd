extends SceneTree

# Headless contract test for the core player controller and orbit camera.
# Run: godot --headless --path godot/next --script tests/player_controller_test.gd

const PlayerType = preload("res://scripts/player_controller.gd")
const CameraType = preload("res://scripts/third_person_camera.gd")
const Config = preload("res://scripts/world_config.gd")

var failures := 0

func _initialize():
	call_deferred("_run")

func _check(condition:bool, label:String):
	if not condition:
		failures += 1
		print("FAIL: ", label)

func _box(center:Vector3, size:Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = center
	body.collision_layer = Config.PHYSICS_LAYER_WORLD
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	return body

func _frames(count:int):
	for _i in range(count):
		await physics_frame

func _reset(player, spot:Vector3, yaw:float):
	player.teleport(spot)
	player.camera_yaw = yaw
	player.move_input = Vector2.ZERO
	player.sprint_input = false

func _run():
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(_box(Vector3(0, -0.5, 0), Vector3(60, 1, 60)))
	world.add_child(_box(Vector3(0, 1.5, -6), Vector3(10, 3, 1)))

	var player = PlayerType.new()
	player.use_input_actions = false
	player.respawn_position = Vector3(0, 0.1, 5)
	world.add_child(player)
	player.position = Vector3(0, 0.1, 0)
	player.enabled = true
	await _frames(30)
	_check(player.is_on_floor(), "player settles on the floor")

	# Collision shape follows the authoritative world scale.
	var shape:CapsuleShape3D = player.get_child(0).shape
	_check(is_equal_approx(shape.height, Config.PLAYER_HEIGHT_M) and is_equal_approx(shape.radius, Config.PLAYER_CAPSULE_RADIUS_M), "capsule matches WorldConfig")

	# Forward with camera yaw 0 walks toward -Z.
	_reset(player, Vector3(0, 0.1, 0), 0.0)
	player.move_input = Vector2(0, -1)
	await _frames(60)
	_check(player.position.z < -2.5 and absf(player.position.x) < 0.2, "forward walks toward -Z")

	# Movement is relative to the camera heading: yaw 90 degrees faces -X.
	_reset(player, Vector3(0, 0.1, 0), PI * 0.5)
	player.move_input = Vector2(0, -1)
	await _frames(30)
	_check(player.position.x < -1.0 and absf(player.position.z) < 0.2, "movement is camera relative")

	# Sprint is faster than walking.
	_reset(player, Vector3(0, 0.1, 0), 0.0)
	player.move_input = Vector2(0, 1)
	await _frames(30)
	var walked := absf(player.position.z)
	_reset(player, Vector3(0, 0.1, 0), 0.0)
	player.move_input = Vector2(0, 1)
	player.sprint_input = true
	await _frames(30)
	_check(absf(player.position.z) > walked + 0.5, "sprint is faster than walking")

	# The wall blocks the capsule.
	_reset(player, Vector3(0, 0.1, 0), 0.0)
	player.move_input = Vector2(0, -1)
	await _frames(180)
	_check(player.position.z > -5.3 and player.position.z < -4.5, "wall stops the player")

	# Jump leaves the floor, stays within a sensible height and lands again.
	_reset(player, Vector3(0, 0.1, 5), 0.0)
	await _frames(20)
	var jumps := [0]
	player.jumped.connect(func(): jumps[0] += 1)
	player.request_jump()
	var peak := 0.0
	for _i in range(90):
		await physics_frame
		peak = maxf(peak, player.position.y)
	_check(jumps[0] == 1, "jump signal fires once")
	_check(peak > 0.5 and peak < 1.6, "jump height is reasonable (peak %.2f)" % peak)
	_check(player.is_on_floor(), "player lands after jumping")

	# World bounds clamp the position.
	player.bounds = Rect2(-15, -15, 30, 30)
	_reset(player, Vector3(14.9, 0.1, 0), -PI * 0.5)
	player.move_input = Vector2(0, -1)
	await _frames(60)
	_check(player.position.x <= 15.001, "bounds clamp x")
	player.bounds = Rect2()

	# Falling out of the world respawns.
	player.position = Vector3(0, -26, 0)
	await _frames(2)
	_check(player.position.distance_to(player.respawn_position) < 0.5, "fall respawn")

	# Disabling freezes the controller.
	_reset(player, Vector3(0, 0.1, 0), 0.0)
	player.enabled = false
	player.move_input = Vector2(0, -1)
	await _frames(30)
	_check(absf(player.position.z) < 0.01 and player.velocity == Vector3.ZERO, "disabled controller does not move")

	# Camera: sits behind the target, orbits, and is pulled in by a wall.
	player.enabled = true
	_reset(player, Vector3(0, 0.1, 0), 0.0)
	var rig = CameraType.new()
	world.add_child(rig)
	rig.target = player
	rig.enabled = true
	rig.reset_view()
	await _frames(5)
	var open_distance:float = rig.camera.global_position.distance_to(rig.global_position)
	_check(open_distance > 4.5 and open_distance < 5.2, "camera at configured distance (%.2f)" % open_distance)
	_check(rig.camera.global_position.z > rig.global_position.z + 3.0, "camera sits behind the player")
	rig.rotate_view(Vector2(0, 100000), 1.0)
	_check(rig.pitch >= deg_to_rad(rig.min_pitch_deg) - 0.0001, "pitch clamps at its minimum")
	rig.rotate_view(Vector2(0, -100000), 1.0)
	_check(rig.pitch <= deg_to_rad(rig.max_pitch_deg) + 0.0001, "pitch clamps at its maximum")
	rig.zoom(100.0)
	_check(rig.arm.spring_length <= rig.max_distance + 0.0001, "zoom clamps")
	rig.reset_view()
	_reset(player, Vector3(0, 0.1, -2), 0.0)
	rig.yaw = PI
	rig._apply()
	rig.snap_to_target()
	await _frames(5)
	var blocked_distance:float = rig.camera.global_position.distance_to(rig.global_position)
	_check(blocked_distance < 4.0, "camera is pulled in by the wall (%.2f)" % blocked_distance)

	if failures == 0:
		print("Player controller contract OK")
	quit(1 if failures > 0 else 0)
