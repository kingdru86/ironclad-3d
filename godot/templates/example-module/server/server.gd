extends RefCounted
## Server provider for __MODULE_ID__.
## Lifecycle hooks are optional; `handle` serves this module's routes.

var greeting := ""


## Runs once per start. Return true, or an error string to fail only this module.
func module_start(context: Dictionary) -> Variant:
	greeting = str(context["config"].get("greeting", ""))
	context["events"].publish("__MODULE_ID__.started", {})
	return true


func module_stop(_context: Dictionary) -> void:
	pass


## Runs each migration step id from the manifest once. Return true when applied.
func module_migrate(step: String, _context: Dictionary) -> Variant:
	return true if step == "001_init" else "unknown migration step"


func handle(method: String, endpoint: String, _body: Dictionary, context: Dictionary) -> Dictionary:
	if method == "GET" and endpoint.get_slice("?", 0) == "/v1/__MODULE_ID__/hello":
		return {"code": 200, "body": {"ok": true, "message": greeting, "viewer": context["viewer"]}}
	return {"code": 404, "body": {"ok": false, "error": "Not found."}}
