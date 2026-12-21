extends RefCounted
## Client side of Realistic Adaptations, the parent every realism feature plugs into.
##
## Sub-modules (Realistic Time, later weather, water, nature, animals, pathing) list `realism` as a
## dependency, so the module manager enables this first and disables them when it goes off. When a
## sub-module is enabled it calls `register(id, label)` on the hub it finds with `hub()`, and calls
## `unregister(id)` when disabled, so the hub always knows which realism features are running.
##
## The hub is published as Engine metadata "realism_hub" while this module is enabled.

const META_KEY := "realism_hub"
const STATUS_PATH := "/v1/realism/status"

## Shared effect strength from the server, 0.0 to 1.0.
var strength := 1.0
var _features := {}
var _asked := false


func module_enable(_manager) -> bool:
	Engine.set_meta(META_KEY, self)
	return true


func module_disable(_manager) -> bool:
	if Engine.has_meta(META_KEY) and Engine.get_meta(META_KEY) == self:
		Engine.remove_meta(META_KEY)
	_features = {}
	_asked = false
	return true


## The enabled hub, or null when the realism module is off or not installed.
static func hub() -> Object:
	return Engine.get_meta(META_KEY) if Engine.has_meta(META_KEY) else null


func register(id: String, label: String) -> void:
	_features[id] = label


func unregister(id: String) -> void:
	_features.erase(id)


## The running realism features as {id: label}.
func features() -> Dictionary:
	return _features.duplicate()


## Asks the server for the shared settings once after sign-in.
func app_tick(_delta: float, app) -> void:
	if app.remote_auth == null or app.remote_auth.session_token.is_empty():
		_asked = false
		return
	if not _asked:
		_asked = true
		app.remote_auth.call_module(STATUS_PATH, {}, HTTPClient.METHOD_GET)


func app_reply(result: Dictionary, _app) -> void:
	if str(result.get("path", "")) != STATUS_PATH or not result.get("ok", false):
		return
	if typeof(result.get("strength")) in [TYPE_INT, TYPE_FLOAT]:
		strength = clampf(float(result["strength"]) / 100.0, 0.0, 1.0)
