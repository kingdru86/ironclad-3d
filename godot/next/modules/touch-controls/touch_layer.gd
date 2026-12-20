extends Control
## Catches touches the interface did not use (buttons and panels take theirs first). A finger
## that lands on the left half of the screen is a movement stick wherever it touches down; one
## on the right half looks around. Each finger is followed by its own index, so both work at
## once.

const Model := preload("res://modules/touch-controls/touch_model.gd")

signal moved(direction: Vector2)
signal looked(relative: Vector2)

var active := true
var _move_finger := -1
var _look_finger := -1
var _origin := Vector2.ZERO
var _pos := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventScreenTouch:
		_touch(event)
	elif event is InputEventScreenDrag:
		_drag(event)


func _touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		var side := Model.side_of(event.position.x, get_viewport_rect().size.x)
		if side == "left" and _move_finger == -1:
			_move_finger = event.index
			_origin = event.position
			_pos = event.position
			queue_redraw()
		elif side == "right" and _look_finger == -1:
			_look_finger = event.index
	elif event.index == _move_finger:
		_release_stick()
	elif event.index == _look_finger:
		_look_finger = -1


func _drag(event: InputEventScreenDrag) -> void:
	if event.index == _move_finger:
		_pos = event.position
		moved.emit(Model.stick(_origin, _pos))
		queue_redraw()
	elif event.index == _look_finger:
		looked.emit(event.relative)


func _release_stick() -> void:
	_move_finger = -1
	moved.emit(Vector2.ZERO)
	queue_redraw()


## Lets go of every finger (the game screen is closing, or the layer is switched off).
func release_all() -> void:
	if _move_finger != -1:
		_release_stick()
	_look_finger = -1


func is_moving() -> bool:
	return _move_finger != -1


func _draw() -> void:
	if _move_finger == -1:
		return
	draw_circle(_origin, Model.STICK_RADIUS, Color(1, 1, 1, 0.10))
	draw_arc(_origin, Model.STICK_RADIUS, 0.0, TAU, 48, Color("#d9a957"), 2.0)
	draw_circle(Model.knob_at(_origin, _pos), 26.0, Color(1, 1, 1, 0.35))
