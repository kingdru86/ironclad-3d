extends SceneTree

## The items client: it joins the "items" channel once per connection, keeps the bag the server
## sends, publishes it, forwards use/discard, and turns refusals into notices.

const Items := preload("res://modules/items/provider.gd")
const ScreenIds := preload("res://scripts/screens/screen_ids.gd")

var failures := 0


class Bus:
	extends RefCounted
	signal published(topic, payload)
	var seen: Array = []

	func publish(topic: String, payload: Dictionary) -> void:
		seen.append([topic, payload])
		published.emit(topic, payload)


class Manager:
	extends RefCounted
	var event_bus := Bus.new()


class FakeWorld:
	extends RefCounted
	var online := true
	var session := 1
	var sent: Array = []
	var handler: Callable

	func listen(_channel: String, callable: Callable) -> void:
		handler = callable

	func unlisten(_channel: String) -> void:
		handler = Callable()

	func is_online() -> bool:
		return online

	func send(_channel: String, message: Dictionary, _reliable := true) -> bool:
		sent.append(message)
		return true


class FakeApp:
	extends RefCounted
	var screen = ScreenIds.Screen.GAME
	var module_manager = null


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func _init() -> void:
	var manager := Manager.new()
	var world := FakeWorld.new()
	var app := FakeApp.new()
	var items := Items.new()
	items.world_override = world
	check(items.module_enable(manager), "enables")
	items.app_tick(0.1, app)
	check(world.sent == [{"op": "join"}], "joins once the world is online")
	items.app_tick(0.1, app)
	check(world.sent.size() == 1, "does not join twice in one session")
	world.handler.call({"op": "bag", "gold": 120, "capacity": 30, "slots": [{"slot": 0, "id": "heal_potion", "name": "Heal Potion", "qty": 3}]})
	check(items.gold == 120 and items.capacity == 30 and items.slots.size() == 1, "keeps the bag the server sent")
	check(manager.event_bus.seen.back()[0] == "items.bag" and manager.event_bus.seen.back()[1]["gold"] == 120, "publishes items.bag")
	world.handler.call({"op": "bag", "gold": 1, "capacity": 30, "slots": "junk"})
	check(items.slots.is_empty(), "junk slots read as empty")
	manager.event_bus.publish("items.use", {"slot": 2})
	manager.event_bus.publish("items.discard", {"slot": 1, "qty": 4})
	manager.event_bus.publish("items.request", {})
	check(world.sent.slice(1) == [{"op": "use", "slot": 2}, {"op": "discard", "slot": 1, "qty": 4}, {"op": "bag"}], "forwards use, discard and request")
	world.handler.call({"op": "denied", "reason": "use"})
	check(manager.event_bus.seen.back() == ["items.notice", {"text": "That cannot be used"}], "a refusal becomes a readable notice")
	world.handler.call({"op": "denied", "reason": "zzz"})
	check(manager.event_bus.seen.back()[1]["text"] == "Refused", "an unknown reason still gets a notice")
	world.session = 2
	items.app_tick(0.1, app)
	check(world.sent.back() == {"op": "join"} and items.gold == 0, "a new connection clears the bag and joins again")
	world.online = false
	var before := world.sent.size()
	manager.event_bus.publish("items.use", {"slot": 0})
	check(world.sent.size() == before, "nothing is sent while offline")
	items.module_disable(manager)
	check(not world.handler.is_valid(), "disabling stops listening")
	print("items client test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
