extends SceneTree
## Runs the module alone against the kernel host.
##   godot --headless --path godot/server --script modules/__MODULE_ID__/tests/module_test.gd

const Host := preload("res://modkit/host.gd")
const Provider := preload("res://modules/__MODULE_ID__/server.gd")


func _init() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://modules/__MODULE_ID__/manifest.json"))
	var host := Host.new("server", 1)
	host.loader = func(_manifest: Dictionary) -> Object: return Provider.new()
	var added: Dictionary = host.register(raw, "res://modules/__MODULE_ID__")
	host.enable_all()
	var failures: int = 0
	if not added["ok"]:
		failures += 1
		printerr("FAIL: manifest ", added["errors"])
	if not host.is_enabled("__MODULE_ID__"):
		failures += 1
		printerr("FAIL: module did not start: ", host.reason_of("__MODULE_ID__"))
	host.disable("__MODULE_ID__")
	if host.is_enabled("__MODULE_ID__"):
		failures += 1
		printerr("FAIL: module did not stop")
	print("__MODULE_ID__: %d failures" % failures)
	quit(1 if failures > 0 else 0)
