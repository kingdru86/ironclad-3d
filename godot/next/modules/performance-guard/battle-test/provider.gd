extends RefCounted
## The battle test button on the Graphics page. It plays the same fight in every graphics mode
## the running parts offer and reports the frame rates; the player's choices come back afterwards.
## Without this part the button is not shown.

const BattleBenchmark = preload("res://modules/performance-guard/battle-test/battle_benchmark.gd")
const ID := "performance-battle-test"

var _test: Node


func module_enable(_manager) -> bool:
	var hub := _hub()
	if hub != null:
		hub.register(ID, self)
	return true


func module_disable(_manager) -> bool:
	if _test != null and is_instance_valid(_test):
		_test.queue_free()
	_test = null
	var hub := _hub()
	if hub != null:
		hub.unregister(ID)
	return true


func performance_page_actions(page) -> void:
	var start := Button.new()
	start.text = "RUN BATTLE TEST (about 1 minute)"
	start.pressed.connect(start_test)
	page.add_child(start)


## Starts the test over the current screen. Does nothing before the game is running, while a
## test runs, or when no part offers a graphics mode.
func start_test() -> void:
	var hub := _hub()
	if hub == null or hub.app == null or (_test != null and is_instance_valid(_test)):
		return
	var modes: Array = hub.available_presets()
	if modes.is_empty():
		return
	_test = BattleBenchmark.new()
	_test.name = "BattleBenchmark"
	_test.modes = modes
	_test.device_profile = hub.device_profile
	_test.build_lods = hub.build_lods
	_test.choose_preset = hub.choose_preset
	hub.app.add_child(_test)
	_test.start(hub.settings, hub.apply)


func _hub() -> Object:
	return Engine.get_meta("performance_hub") if Engine.has_meta("performance_hub") else null
