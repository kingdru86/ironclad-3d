extends RefCounted
## Items, client side. Keeps the newest copy of the player's bag that the server sent and tells
## the rest of the game about it. The server owns the bag; this module only asks to use or discard.
##
## Rides on the world-network connection (channel "items"). Called every frame by the app through
## the generic hook app_tick(delta, app).
##
## Events it publishes:  items.bag {gold, capacity, slots}   items.notice {text}
## Events it listens to: items.request {}   items.use {slot}   items.discard {slot, qty}

const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const CHANNEL := "items"
const REASONS := {
	"slot": "Nothing in that slot",
	"use": "That cannot be used",
	"unavailable": "Cannot use that right now",
	"busy": "Too fast",
}

var gold: int = 0
var capacity: int = 0
## [{"slot", "id", "name", "qty", "rarity", "color", "bp", ...}] in bag order.
var slots: Array = []
## Tests set this to a stand-in for the world-network provider.
var world_override = null

var _events
var _app
var _world
var _session := -1


func module_enable(manager) -> bool:
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
	return true


func module_disable(_manager) -> bool:
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	_reset()
	if _world != null:
		_world.unlisten(CHANNEL)
		_world = null
	return true


func app_tick(_delta: float, app) -> void:
	_app = app
	var world = _world_provider()
	if world != _world:
		if _world != null:
			_world.unlisten(CHANNEL)
		_world = world
		if _world != null:
			_world.listen(CHANNEL, _message)
	if _world == null or app.screen != ScreenIds.Screen.GAME or not _world.is_online():
		if _session != -1:
			_reset()
		return
	if _session != _world.session:
		_reset()
		_session = _world.session
		_world.send(CHANNEL, {"op": "join"})


func _world_provider():
	if world_override != null:
		return world_override
	if _app == null or _app.module_manager.get_state("world-network") != "enabled":
		return null
	return _app.module_manager.modules.get("world-network", {}).get("provider")


func _reset() -> void:
	_session = -1
	gold = 0
	capacity = 0
	slots = []
	_publish("items.bag", snapshot())


func snapshot() -> Dictionary:
	return {"gold": gold, "capacity": capacity, "slots": slots.duplicate(true)}


func _message(message: Dictionary) -> void:
	match str(message.get("op", "")):
		"bag":
			gold = int(message.get("gold", 0))
			capacity = int(message.get("capacity", 0))
			slots = message.get("slots", []) if message.get("slots") is Array else []
			_publish("items.bag", snapshot())
		"used":
			_publish("items.notice", {"text": "Used %s" % str(message.get("name", message.get("id", "item")))})
		"denied":
			_publish("items.notice", {"text": str(REASONS.get(str(message.get("reason", "")), "Refused"))})


func _on_event(topic: String, payload: Dictionary) -> void:
	if _world == null or not _world.is_online():
		return
	if topic == "items.request":
		_world.send(CHANNEL, {"op": "bag"})
	elif topic == "items.use":
		_world.send(CHANNEL, {"op": "use", "slot": int(payload.get("slot", -1))})
	elif topic == "items.discard":
		_world.send(CHANNEL, {"op": "discard", "slot": int(payload.get("slot", -1)), "qty": int(payload.get("qty", 1))})


func _publish(topic: String, payload: Dictionary) -> void:
	if _events != null:
		_events.publish(topic, payload)
