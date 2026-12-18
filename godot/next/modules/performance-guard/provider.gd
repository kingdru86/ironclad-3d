extends RefCounted
## Client side of the performance guard. When the module is on, a MobileFPSGuard node is added
## to the app. It adjusts the 3D mesh level-of-detail threshold to keep the frame rate above
## the floor, and returns everything to normal when the module is turned off.
## Without this module the game renders exactly as before.

const MobileFPSGuard = preload("res://modules/performance-guard/mobile_fps_guard.gd")

var _guard: Node


## Starts the module. The guard node is created on the first app tick, when the app exists.
func module_enable(_manager) -> bool:
	return true


## Stops the guard and restores the settings it changed.
func module_disable(_manager) -> bool:
	if _guard != null and is_instance_valid(_guard):
		_guard.shutdown()
		_guard.queue_free()
	_guard = null
	return true


## Called every frame by the app; adds the guard once.
func app_tick(_delta: float, app) -> void:
	if _guard == null or not is_instance_valid(_guard):
		_guard = MobileFPSGuard.new()
		_guard.name = "MobileFPSGuard"
		app.add_child(_guard)
