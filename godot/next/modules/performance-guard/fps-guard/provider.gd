extends RefCounted
## The "Auto" preset: a MobileFPSGuard node that adjusts detail while playing. It runs while
## the player's preset is Auto and is paused under any other preset. Turning this part off puts
## back everything the guard changed. Without it there is no Auto preset.

const MobileFPSGuard = preload("res://modules/performance-guard/fps-guard/mobile_fps_guard.gd")
const ID := "performance-fps-guard"

var _guard: Node


func module_enable(_manager) -> bool:
	var hub := _hub()
	if hub != null:
		hub.register(ID, self)
	return true


## Stops the guard (which restores what it changed) and leaves the hub.
func module_disable(_manager) -> bool:
	if _guard != null and is_instance_valid(_guard):
		_guard.shutdown()
		_guard.queue_free()
	_guard = null
	var hub := _hub()
	if hub != null:
		hub.unregister(ID)
	return true


## Starts the guard on the first tick, then lets the hub apply the choices so a fixed preset
## can pause it at once.
func app_tick(_delta: float, app) -> void:
	if _guard != null and is_instance_valid(_guard):
		return
	_guard = MobileFPSGuard.new()
	_guard.name = "MobileFPSGuard"
	app.add_child(_guard)
	var hub := _hub()
	if hub != null:
		hub.apply()


## The guard node, or null before the first tick.
func guard() -> Node:
	return _guard


func performance_presets() -> Array:
	return ["auto"]


## Runs the guard under Auto and pauses it under any other preset.
func performance_apply(settings, _app) -> void:
	if _guard == null or not is_instance_valid(_guard):
		return
	if settings.is_auto():
		_guard.resume()
	else:
		_guard.pause()


## Under Auto the page explains what Auto does.
func performance_page_controls(page) -> void:
	if page.settings.is_auto():
		page.add_title("Auto adjusts detail while you play to keep the game smooth.", 12)


func _hub() -> Object:
	return Engine.get_meta("performance_hub") if Engine.has_meta("performance_hub") else null
