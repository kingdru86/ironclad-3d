extends SceneTree
## Realistic Adaptations hub: sub-modules register while enabled, the hub is gone when it is off,
## and the module manager switches a sub-module off with its parent.

const Hub = preload("res://modules/realism/provider.gd")
const TimeModule = preload("res://modules/realistic-time/provider.gd")
var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", label)


func _initialize() -> void:
	var hub := Hub.new()
	check(Hub.hub() == null, "no hub before enable")
	hub.module_enable(null)
	check(Hub.hub() == hub, "hub published while enabled")
	var time := TimeModule.new()
	time.module_enable(null)
	check(hub.features().has("realistic-time"), "time registers with the hub")
	time.module_disable(null)
	check(not hub.features().has("realistic-time"), "time unregisters when disabled")
	hub.app_reply({"path": Hub.STATUS_PATH, "ok": true, "strength": 40}, null)
	check(is_equal_approx(hub.strength, 0.4), "strength read from server")
	hub.app_reply({"path": Hub.STATUS_PATH, "ok": true, "strength": "x"}, null)
	check(is_equal_approx(hub.strength, 0.4), "malformed strength ignored")
	hub.module_disable(null)
	check(Hub.hub() == null, "hub removed when disabled")
	time.module_enable(null)
	check(true, "time works without the hub")
	var manager = load("res://scripts/module_manager.gd").new()
	var stubs := {}
	for id in ["core-auth", "core-social", "core-world"]:
		stubs[id] = RefCounted.new()
	manager.initialize_catalog("res://modules/modules.json", stubs)
	check(manager.get_state("realism") == "enabled" and manager.get_state("realistic-time") == "enabled", "both start enabled")
	check(not manager.disable("realism"), "parent cannot be switched off while a sub-module runs")
	check(manager.get_state("realism") == "enabled", "parent still on after refusal")
	check(manager.disable("realistic-time") and manager.disable("realism"), "sub-module off, then parent off")
	check(manager.get_state("core-auth") == "enabled", "the rest of the game is unaffected")
	check(not manager.enable("realistic-time") or manager.get_state("realistic-time") != "enabled", "sub-module cannot start without its parent")
	check(manager.enable("realism") and manager.enable("realistic-time"), "parent first, then sub-module")
	print("Realism hub: %d failures" % failures)
	quit(failures)
