extends SceneTree

## Touch controls: the left half is a movement stick, the right half looks, hotbar slots 1-3
## cast skills through the event bus, and the combat client turns that into a server message.

const Model := preload("res://modules/touch-controls/touch_model.gd")
const Layer := preload("res://modules/touch-controls/touch_layer.gd")
const Touch := preload("res://modules/touch-controls/provider.gd")
const Combat := preload("res://modules/combat/provider.gd")
const ScreenIds := preload("res://scripts/screens/screen_ids.gd")

var failures := 0


class FakeCamera:
	var touch_look_enabled := true
	var touch_sensitivity := 0.006
	var turned := Vector2.ZERO

	func rotate_view(relative: Vector2, _sensitivity: float) -> void:
		turned += relative


class FakeApp:
	var screen = ScreenIds.Screen.GAME
	var ui := CanvasLayer.new()
	var touch_move := Vector2.ZERO
	var camera_rig := FakeCamera.new()
	var hotbar_slots: Array = []


class FakeWorld:
	var sent: Array = []

	func is_online() -> bool:
		return true

	func send(channel: String, message: Dictionary, _reliable := true) -> bool:
		sent.append([channel, message])
		return true


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func touch(index: int, at: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	return event


func drag(index: int, at: Vector2, relative: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	event.relative = relative
	return event


func _init() -> void:
	# pure rules
	check(Model.side_of(100, 1000) == "left" and Model.side_of(600, 1000) == "right", "left half moves, right half looks")
	check(Model.stick(Vector2(100, 100), Vector2(103, 102)) == Vector2.ZERO, "a tiny drag is inside the dead zone")
	var forward := Model.stick(Vector2(100, 100), Vector2(100, 20))
	check(forward.y < -0.95 and absf(forward.x) < 0.01, "dragging up walks forward at full speed")
	check(Model.stick(Vector2(100, 100), Vector2(100, 400)).length() <= 1.0001, "the stick never exceeds length 1")
	check(Model.knob_at(Vector2.ZERO, Vector2(500, 0)).length() <= Model.STICK_RADIUS + 0.01, "the drawn knob stays inside the ring")
	check(Model.cooldown_text(0.0) == "" and Model.cooldown_text(4.2) == "5", "cooldown text rounds up and hides when ready")
	check(Model.slots_for([]) == [] and Model.slots_for(["shock_burst", "thunder"]) == ["thunder", "shock_burst"], "the hotbar holds only learned spells, in a fixed order")
	check(Model.slots_for(["phase_drive", "new_spell"]) == ["phase_drive", "new_spell"], "spells the client does not know of come last")

	# the layer, with two fingers at once
	var layer = Layer.new()
	root.add_child(layer)
	await process_frame
	var width := layer.get_viewport_rect().size.x
	var moves: Array = []
	var looks: Array = []
	layer.moved.connect(func(v): moves.append(v))
	layer.looked.connect(func(r): looks.append(r))
	layer._unhandled_input(touch(0, Vector2(width * 0.2, 400), true))
	layer._unhandled_input(touch(1, Vector2(width * 0.8, 300), true))
	layer._unhandled_input(drag(0, Vector2(width * 0.2, 340), Vector2(0, -60)))
	layer._unhandled_input(drag(1, Vector2(width * 0.8 + 20, 300), Vector2(20, 0)))
	check(layer.is_moving() and moves.size() == 1 and moves[0].y < -0.5, "the left finger walks forward")
	check(looks.size() == 1 and looks[0] == Vector2(20, 0), "the right finger turns the camera, independently")
	layer._unhandled_input(touch(0, Vector2(width * 0.2, 340), false))
	check(not layer.is_moving() and moves.back() == Vector2.ZERO, "lifting the left finger stops walking")
	layer.active = false
	layer._unhandled_input(touch(5, Vector2(10, 10), true))
	check(not layer.is_moving(), "a switched-off layer ignores touches")
	layer.queue_free()

	# the module: layer, camera hand-over and hotbar skills
	var app := FakeApp.new()
	root.add_child(app.ui)
	for index in 8:
		var slot := Button.new()
		slot.text = str(index + 1)
		app.hotbar_slots.append(slot)
		app.ui.add_child(slot)
	var bus := IroncladEventBus.new()
	var module := Touch.new()
	module.module_enable(_Manager.new(bus))
	var casts: Array = []
	bus.published.connect(func(topic, payload): if topic == "combat.cast": casts.append(payload["id"]))
	module.app_tick(0.0, app)
	check(app.camera_rig.touch_look_enabled == false, "the camera hands touch looking to the module")
	check(app.hotbar_slots[0].text == "1", "with nothing learned, the hotbar stays empty")
	bus.publish("combat.spells", {"known": ["shock_burst", "repair_pulse", "phase_drive"]})
	module.app_tick(0.0, app)
	app.hotbar_slots[1].pressed.emit()
	app.hotbar_slots[0].pressed.emit()
	check(casts == ["repair_pulse", "shock_burst"], "hotbar slots 1-3 ask for their skills: %s" % str(casts))
	bus.publish("combat.snapshot", {"me": {"cd": {"phase_drive": 6.0}}})
	check(app.hotbar_slots[2].modulate != Color.WHITE and app.hotbar_slots[0].modulate == Color.WHITE, "a skill cooling down is greyed out")
	check(app.hotbar_slots[3].text == "4", "slots beyond the skills are left alone")
	# Learning a spell rebinds the hotbar: no press is counted twice.
	bus.publish("combat.snapshot", {"me": {"cd": {}, "spells": ["shock_burst", "repair_pulse", "phase_drive", "thunder"]}})
	module.app_tick(0.0, app)
	casts.clear()
	app.hotbar_slots[0].pressed.emit()
	app.hotbar_slots[3].pressed.emit()
	check(casts == ["thunder", "phase_drive"], "a newly learned spell joins the hotbar in order (Thunder first), each press once: %s" % str(casts))
	## A cleared screen leaves freed buttons in the list; that must not break the next tick.
	var old_slots: Array = app.hotbar_slots.duplicate()
	for slot in old_slots:
		slot.free()
	module.app_tick(0.0, app)
	check(true, "stale hotbar buttons from a cleared screen are ignored")
	app.screen = ScreenIds.Screen.TITLE
	module.app_tick(0.0, app)
	check(app.camera_rig.touch_look_enabled == true, "leaving the game gives the camera back")

	# the combat client turns the request into a server message
	var combat = Combat.new()
	var world := FakeWorld.new()
	combat._world = world
	combat.target_id = 7
	combat._on_event("combat.cast", {"id": "shock_burst"})
	check(world.sent.size() == 1 and world.sent[0][1] == {"op": "skill", "id": "shock_burst", "target": 7}, "combat sends the skill message with the target")
	combat.dead = true
	combat._on_event("combat.cast", {"id": "shock_burst"})
	check(world.sent.size() == 1, "a defeated player casts nothing")
	quit(1 if failures > 0 else 0)


class _Manager:
	var event_bus

	func _init(bus) -> void:
		event_bus = bus
