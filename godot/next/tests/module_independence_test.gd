extends SceneTree

## Optional client modules can be disabled, blocked by a server that lacks their
## counterpart, removed and restored without affecting the rest of the app.

const ManagerType = preload("res://scripts/module_manager.gd")
const CORE := ["core-auth", "core-social", "core-world"]

var failures: int = 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func make_manager() -> ModuleManager:
	var manager := ManagerType.new()
	var stubs: Dictionary = {}
	for id in CORE:
		stubs[id] = RefCounted.new()
	manager.initialize_catalog("res://modules/modules.json", stubs)
	return manager


func _initialize() -> void:
	var manager: ModuleManager = make_manager()
	check(manager.get_state("profile-media") == "enabled", "media starts enabled")
	var slot := "profile.media-editor"
	check(manager.ui_factories.has(slot), "media registered its UI slot")

	manager.disable("profile-media")
	check(manager.get_state("profile-media") == "disabled", "media disabled")
	check(manager.build_ui(slot, {}) == null, "disabled module builds no UI")
	check(not manager.ui_factories.has(slot), "disabled module drops its slots")
	check(manager.get_state("core-auth") == "enabled" and manager.get_state("community-dashboard") == "enabled", "other modules unaffected")
	manager.enable("profile-media")
	check(manager.ui_factories.has(slot), "re-enabled module registers its UI again")

	manager.apply_server_report({"modules": [{"id": "profile-avatars", "version": "1.0.0", "state": "enabled"}]})
	check(manager.get_state("profile-media") == "blocked", "server without media blocks the client module")
	check("profile-media" in manager.get_error("profile-media"), "reason names the missing server module")
	check(manager.get_state("profile-avatars") == "enabled", "client module whose server module exists keeps running")
	check(manager.get_state("core-social") == "enabled", "core stays up")
	manager.apply_server_report({"modules": [{"id": "profile-media", "version": "1.0.0", "state": "enabled"}, {"id": "profile-avatars", "version": "1.0.0", "state": "enabled"}]})
	check(manager.get_state("profile-media") == "enabled", "module returns when the server provides it")
	manager.apply_server_report({"modules": [{"id": "profile-media", "version": "2.0.0", "state": "enabled"}]})
	check(manager.get_state("profile-media") == "blocked", "incompatible server version blocks the module")
	manager.clear_server_report()
	check(manager.get_state("profile-media") == "enabled", "offline: modules keep working")

	var broken := make_manager()
	check(broken.register_manifest({"id": "orphan", "version": "1.0.0", "dependencies": ["ghost"]}), "orphan registers")
	check(not broken.enable_all(), "enable_all reports a problem")
	check(broken.get_state("orphan") == "blocked" and broken.get_state("core-auth") == "enabled", "orphan blocked, everything else runs")

	print("Client module independence: %d failures" % failures)
	quit(1 if failures > 0 else 0)
