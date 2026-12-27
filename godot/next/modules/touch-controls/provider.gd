extends RefCounted
## Touch controls (client): move with the left half of the screen, look with the right half,
## and cast skills from the hotbar. It replaces the old on-screen arrow pad while it is on.
##
## Skills: hotbar slots 1-3 become Shock Burst, Repair Pulse and Phase Drive, and slot 4 the class
## spell (Thunder for Sorcerers, Heal for Clerics). Tapping one asks
## the combat client to cast it (event bus topic "combat.cast"); the cooldown shows on the
## slot, read from the "combat.snapshot" topic. Without the combat client nothing happens.

const Model := preload("res://modules/touch-controls/touch_model.gd")
const Layer := preload("res://modules/touch-controls/touch_layer.gd")
const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const ART := "res://modules/combat-hud/art/skills/%s.png"

var _app
var _events
var _layer: Control
var _slots: Array = []
## One countdown label per skill slot, drawn over the icon.
var _timers: Array = []
## The skill on each bound hotbar slot (see touch_model.slots_for).
var _ids: Array = []
var _cooldowns: Dictionary = {}


func module_enable(manager) -> bool:
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
	return true


func module_disable(_manager) -> bool:
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	_stop()
	return true


func _on_event(topic: String, payload: Dictionary) -> void:
	if topic == "combat.snapshot" and payload.get("me") is Dictionary:
		var cd = payload["me"].get("cd", {})
		_cooldowns = cd if cd is Dictionary else {}
		_show_cooldowns()


func app_tick(_delta: float, app) -> void:
	_app = app
	if app.screen != ScreenIds.Screen.GAME:
		_stop()
		return
	if _layer == null:
		_layer = Layer.new()
		_layer.moved.connect(func(direction): _app.touch_move = direction)
		_layer.looked.connect(func(relative): _app.camera_rig.rotate_view(relative, _app.camera_rig.touch_sensitivity))
		app.ui.add_child(_layer)
		app.camera_rig.touch_look_enabled = false
	_bind_hotbar()


func _stop() -> void:
	if _layer != null:
		_layer.release_all()
		_layer.queue_free()
		_layer = null
	if _app != null:
		_app.camera_rig.touch_look_enabled = true
	_slots = []
	_timers = []


## Gives hotbar slots 1-3 their skills. The hotbar is rebuilt whenever the game screen is,
## so this runs again for new buttons.
func _bind_hotbar() -> void:
	var slots: Array = _app.hotbar_slots
	## The list can still hold buttons of a screen that was just cleared; wait for the new ones.
	if slots.is_empty() or slots.any(func(slot): return not is_instance_valid(slot)):
		return
	if not _slots.is_empty() and _slots[0] == slots[0]:
		return
	_slots = slots.duplicate()
	_timers = []
	_ids = Model.slots_for(str(_app.get("selected_class")))
	for index in mini(_ids.size(), slots.size()):
		var id: String = _ids[index]
		var slot: Button = slots[index]
		var path := ART % id
		if not ResourceLoader.exists(path):
			path = ART % str(Model.ICON_STAND_INS.get(id, id))
		if ResourceLoader.exists(path):
			slot.icon = load(path)
			slot.expand_icon = true
			slot.text = ""
		else:
			slot.text = id.get_slice("_", 0).substr(0, 4).to_upper()
		slot.pressed.connect(func(): cast(id))
		var timer := Label.new()
		timer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		timer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		timer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		timer.add_theme_font_size_override("font_size", 26)
		timer.add_theme_color_override("font_outline_color", Color("#0d2437"))
		timer.add_theme_constant_override("outline_size", 7)
		slot.add_child(timer)
		_timers.append(timer)
	_show_cooldowns()


func cast(id: String) -> void:
	if _events != null:
		_events.publish("combat.cast", {"id": id})


func _show_cooldowns() -> void:
	for index in mini(_ids.size(), _slots.size()):
		if not is_instance_valid(_slots[index]) or index >= _timers.size() or not is_instance_valid(_timers[index]):
			continue
		var slot: Button = _slots[index]
		var left := float(_cooldowns.get(_ids[index], 0.0))
		slot.modulate = Color(0.5, 0.5, 0.55) if left > 0.0 else Color.WHITE
		_timers[index].text = Model.cooldown_text(left)
		slot.tooltip_text = Model.cooldown_text(left)
