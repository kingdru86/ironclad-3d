class_name ThirdPersonCamera
extends Node3D

## Core orbit camera for the third-person player. The rig sits at the target's
## shoulder height; a SpringArm3D pulls the camera in when world geometry is in
## the way, so it never clips through buildings.
##
## Controls (only while enabled): hold right mouse button and drag to orbit,
## mouse wheel or pinch to zoom, one-finger drag on touch screens to orbit.
## `yaw` is exposed so a movement controller can walk relative to the view.

const Config = preload("res://scripts/world_config.gd")

@export var distance := 5.0
@export var min_distance := 2.0
@export var max_distance := 9.0
@export var zoom_step := 0.6
@export var shoulder_height := 1.55
@export var mouse_sensitivity := 0.005
@export var touch_sensitivity := 0.006
@export var follow_smoothing := 14.0
@export var min_pitch_deg := -70.0
@export var max_pitch_deg := 15.0
@export var default_pitch_deg := -18.0
@export var field_of_view := 55.0

var target:Node3D
var yaw := 0.0
var pitch := deg_to_rad(-18.0)
var camera:Camera3D
var arm:SpringArm3D
var enabled := false:
	set(value):
		enabled = value
		if not value:
			_set_orbiting(false)

var _orbiting := false
## Off while the touch-controls module turns the camera itself from the right half of the screen.
var touch_look_enabled := true

func _init():
	arm = SpringArm3D.new()
	arm.name = "Arm"
	arm.spring_length = distance
	arm.margin = 0.05
	arm.collision_mask = Config.PHYSICS_LAYER_WORLD
	var probe := SphereShape3D.new()
	probe.radius = 0.3
	arm.shape = probe
	add_child(arm)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = field_of_view
	arm.add_child(camera)
	pitch = deg_to_rad(default_pitch_deg)
	_apply()

func _ready():
	camera.current = true

func _exit_tree():
	_set_orbiting(false)

func _notification(what:int):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_set_orbiting(false)

func reset_view():
	yaw = 0.0
	pitch = deg_to_rad(default_pitch_deg)
	arm.spring_length = clampf(distance, min_distance, max_distance)
	_apply()
	snap_to_target()

func snap_to_target():
	if target == null or not is_instance_valid(target):
		return
	var goal := target.global_position if target.is_inside_tree() else target.position
	goal += Vector3.UP * shoulder_height
	if is_inside_tree():
		global_position = goal
	else:
		position = goal

func rotate_view(relative:Vector2, sensitivity:float):
	yaw -= relative.x * sensitivity
	pitch = clampf(pitch - relative.y * sensitivity, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_apply()

func zoom(amount:float):
	arm.spring_length = clampf(arm.spring_length + amount, min_distance, max_distance)

func _apply():
	rotation.y = yaw
	arm.rotation.x = pitch

func _physics_process(delta:float):
	if not enabled or target == null or not is_instance_valid(target):
		return
	var goal := target.global_position + Vector3.UP * shoulder_height
	global_position = global_position.lerp(goal, 1.0 - exp(-follow_smoothing * delta))

func _input(event:InputEvent):
	# Release and motion are read before the GUI so a HUD panel under the
	# cursor can never leave the mouse captured.
	if not enabled or not _orbiting:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		_set_orbiting(false)
	elif event is InputEventMouseMotion:
		rotate_view(event.relative, mouse_sensitivity)

func _unhandled_input(event:InputEvent):
	if not enabled:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_set_orbiting(true)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(-zoom_step)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(zoom_step)
	elif event is InputEventScreenDrag and touch_look_enabled:
		rotate_view(event.relative, touch_sensitivity)
	elif event is InputEventMagnifyGesture:
		zoom(-(event.factor - 1.0) * 4.0)

func _set_orbiting(value:bool):
	if _orbiting == value:
		return
	_orbiting = value
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if value else Input.MOUSE_MODE_VISIBLE
