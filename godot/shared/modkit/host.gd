extends RefCounted
## Module host: dependency resolution and lifecycle for one side (client or server).
##
## Lifecycle states:
##   registered  manifest accepted, not started yet
##   enabled     running
##   disabled    switched off by the operator (persisted)
##   blocked     cannot run: missing/incompatible/disabled dependency, conflict,
##               core API mismatch, or a missing counterpart module
##   failed      manifest, configuration, migration or start-up error
## A blocked or failed module never stops unrelated modules from starting.
##
## A provider is any object created by the `loader` callable. All hooks are
## optional:
##   module_migrate(step: String, context: Dictionary) -> true | error text
##   module_start(context: Dictionary) -> true | error text
##   module_stop(context: Dictionary) -> void
## The context dictionary carries id, manifest, config, services, events,
## data_dir and base_dir.

const Manifest := preload("res://modkit/manifest.gd")
const Semver := preload("res://modkit/semver.gd")
const ConfigRules := preload("res://modkit/config.gd")
const ServiceRegistry := preload("res://modkit/services.gd")
const EventBus := preload("res://modkit/events.gd")
const StateStore := preload("res://modkit/state_store.gd")

var side: String
var core_api: int
var services := ServiceRegistry.new()
var events := EventBus.new()
var state_store: StateStore
## Callable(manifest: Dictionary) -> Object, or null when the entrypoint cannot load.
var loader: Callable
## Folder that holds per-module data directories (data_root/<id>/).
var data_root: String = ""
## Operator configuration overrides: {module_id: {setting: value}}.
var config_overrides: Dictionary = {}
## Optional Callable(id: String, state: String, reason: String), called after every state change.
var on_state_change: Callable

var _records: Dictionary = {}
var _remote: Variant = null


func _init(host_side: String, api_version: int, store: StateStore = null) -> void:
	side = host_side
	core_api = api_version
	state_store = store if store != null else StateStore.new()


## Adds a manifest. Invalid manifests are recorded as failed under a safe label
## and reported, but never raise. `base_dir` is the folder holding the manifest.
func register(raw: Variant, base_dir: String = "") -> Dictionary:
	var parsed: Dictionary = Manifest.normalize(raw, side)
	var manifest: Dictionary = parsed["manifest"]
	var id: String = str(manifest.get("id", ""))
	if not parsed["ok"]:
		var label: String = id if not id.is_empty() else "invalid-%d" % _records.size()
		_records[label] = _record(manifest, base_dir, "failed", "; ".join(parsed["errors"]))
		return {"ok": false, "id": label, "errors": parsed["errors"]}
	if _records.has(id):
		return {"ok": false, "id": id, "errors": ["duplicate module id"]}
	_records[id] = _record(manifest, base_dir, "registered", "")
	return {"ok": true, "id": id, "errors": []}


## Forgets a module's code while keeping its stored data and bookkeeping.
func unregister(id: String) -> bool:
	if not _records.has(id):
		return false
	_stop(id)
	_records.erase(id)
	reconcile()
	return true


func ids() -> Array:
	var result: Array = _records.keys()
	result.sort()
	return result


func has_module(id: String) -> bool:
	return _records.has(id)


func state_of(id: String) -> String:
	return str(_records.get(id, {}).get("state", "absent"))


func reason_of(id: String) -> String:
	return str(_records.get(id, {}).get("reason", ""))


func is_enabled(id: String) -> bool:
	return state_of(id) == "enabled"


func manifest_of(id: String) -> Dictionary:
	return _records.get(id, {}).get("manifest", {})


func config_of(id: String) -> Dictionary:
	return _records.get(id, {}).get("config", {}).duplicate(true)


func provider_of(id: String) -> Object:
	return _records.get(id, {}).get("provider", null)


## Sets the modules that the opposite side reports ({id: version}) so that
## `remote` requirements can be checked. Pass null to skip those checks.
func set_remote_modules(remote_modules: Variant) -> void:
	_remote = remote_modules
	reconcile()


## Public, non-sensitive description of every module.
func report() -> Array:
	var rows: Array = []
	for id in ids():
		var record: Dictionary = _records[id]
		rows.append({
			"id": id,
			"version": record["manifest"].get("version", ""),
			"state": record["state"],
			"reason": record["reason"],
		})
	return rows


## Starts everything that can start. Safe to call repeatedly: running modules
## are left alone, and modules that became startable (for example after a
## dependency was enabled) are picked up.
func reconcile() -> void:
	_stop_unsatisfied()
	for id in _start_order():
		var record: Dictionary = _records[id]
		if record["state"] == "enabled":
			continue
		if record["state"] == "failed" and not record["retry"]:
			continue
		_try_start(id)


func enable_all() -> void:
	reconcile()


## Operator switch: persists the choice, then starts the module and anything
## that was only waiting for it.
func enable(id: String) -> bool:
	if not _records.has(id) or not state_store.set_enabled(id, true):
		return false
	_records[id]["retry"] = true
	reconcile()
	return is_enabled(id)


## Operator switch: persists the choice and stops the module. Modules that
## require it are blocked (not disabled), so enabling it again restores them.
func disable(id: String) -> bool:
	if not _records.has(id) or not state_store.set_enabled(id, false):
		return false
	_stop(id)
	_mark(id, "disabled", "disabled by operator")
	reconcile()
	return true


## Modules that currently run and require `id`.
func dependents_of(id: String) -> Array:
	var result: Array = []
	for other in ids():
		if _records[other]["manifest"].get("requires", {}).has(id) and is_enabled(other):
			result.append(other)
	return result


func shutdown() -> void:
	for id in ids():
		_stop(id)


func _record(manifest: Dictionary, base_dir: String, state: String, reason: String) -> Dictionary:
	return {
		"manifest": manifest, "base_dir": base_dir, "state": state, "reason": reason,
		"config": {}, "provider": null, "retry": false,
	}


## Dependencies first; ties broken alphabetically so startup is deterministic.
func _start_order() -> Array:
	var order: Array = []
	var visiting: Array = []
	for id in ids():
		_visit(id, order, visiting)
	return order


func _visit(id: String, order: Array, visiting: Array) -> void:
	if order.has(id) or visiting.has(id) or not _records.has(id):
		return
	visiting.append(id)
	var wanted: Array = _records[id]["manifest"].get("requires", {}).keys()
	wanted.append_array(_records[id]["manifest"].get("optional", {}).keys())
	wanted.sort()
	for dependency in wanted:
		_visit(dependency, order, visiting)
	visiting.erase(id)
	order.append(id)


## Stops running modules whose requirements stopped being true.
func _stop_unsatisfied() -> void:
	var changed: bool = true
	while changed:
		changed = false
		for id in ids():
			if _records[id]["state"] != "enabled":
				continue
			var problem: String = _requirement_problem(id)
			if not problem.is_empty():
				_stop(id)
				_mark(id, "blocked", problem)
				changed = true


func _try_start(id: String) -> void:
	var record: Dictionary = _records[id]
	var manifest: Dictionary = record["manifest"]
	record["retry"] = false
	if not state_store.is_enabled(id):
		_mark(id, "disabled", "disabled by operator")
		return
	var problem: String = _requirement_problem(id)
	if not problem.is_empty():
		_mark(id, "blocked", problem)
		return
	var installed: String = state_store.installed_version(id)
	if not installed.is_empty() and Semver.compare(installed, manifest["version"]) > 0:
		_mark(id, "blocked", "stored data is from newer version %s" % installed)
		return
	var settings: Dictionary = ConfigRules.resolve(manifest, config_overrides.get(id, {}))
	if not settings["ok"]:
		_mark(id, "failed", "invalid configuration: " + "; ".join(settings["errors"]))
		return
	record["config"] = settings["config"]
	var provider: Object = _load_provider(manifest)
	if not manifest["entrypoint"].is_empty() and provider == null:
		_mark(id, "failed", "entrypoint could not be loaded")
		return
	record["provider"] = provider
	var failure: String = _migrate(id, provider)
	if failure.is_empty():
		failure = _start_provider(id, provider)
	if not failure.is_empty():
		_stop(id)
		_mark(id, "failed", failure)
		return
	state_store.set_version(id, manifest["version"])
	_mark(id, "enabled", "")


func _load_provider(manifest: Dictionary) -> Object:
	return loader.call(manifest) if loader.is_valid() else null


func _migrate(id: String, provider: Object) -> String:
	var done: Array = state_store.applied_migrations(id)
	for step in _records[id]["manifest"]["migrations"]:
		if done.has(step):
			continue
		if provider == null or not provider.has_method("module_migrate"):
			return "migration '%s' needs a module_migrate hook" % step
		var result: Variant = provider.call("module_migrate", step, _context(id))
		if not _succeeded(result):
			return "migration '%s' failed: %s" % [step, _error_text(result)]
		if not state_store.add_migration(id, step):
			return "could not record migration '%s'" % step
	return ""


func _start_provider(id: String, provider: Object) -> String:
	if provider != null and provider.has_method("module_start"):
		var result: Variant = provider.call("module_start", _context(id))
		if not _succeeded(result):
			return "start failed: %s" % _error_text(result)
	for name in _records[id]["manifest"]["provides"]:
		if not services.has_service(name) or services.owner_of(name) != id:
			return "declared service '%s' was not registered" % name
	return ""


func _stop(id: String) -> void:
	var record: Dictionary = _records.get(id, {})
	if record.is_empty():
		return
	var provider: Object = record["provider"]
	if provider != null and is_instance_valid(provider) and provider.has_method("module_stop") and record["state"] == "enabled":
		provider.call("module_stop", _context(id))
	events.unsubscribe_owner(id)
	services.unregister_owner(id)
	record["provider"] = null


func _mark(id: String, state: String, reason: String) -> void:
	var changed: bool = _records[id]["state"] != state
	_records[id]["state"] = state
	_records[id]["reason"] = reason
	if changed and on_state_change.is_valid():
		on_state_change.call(id, state, reason)


func _context(id: String) -> Dictionary:
	var record: Dictionary = _records[id]
	return {
		"id": id,
		"manifest": record["manifest"],
		"config": record["config"].duplicate(true),
		"services": services,
		"events": events,
		"data_dir": data_root.path_join(id) if not data_root.is_empty() else "",
		"base_dir": record["base_dir"],
	}


## Empty string when `id` may run now, otherwise the reason it cannot.
func _requirement_problem(id: String) -> String:
	var manifest: Dictionary = _records[id]["manifest"]
	if core_api < manifest["core_api"]["min"] or core_api > manifest["core_api"]["max"]:
		return "needs core API %d-%d, host provides %d" % [manifest["core_api"]["min"], manifest["core_api"]["max"], core_api]
	for dependency in manifest["requires"]:
		var problem: String = _dependency_problem(dependency, manifest["requires"][dependency])
		if not problem.is_empty():
			return problem
	for optional in manifest["optional"]:
		if is_enabled(optional) and not Semver.satisfies(manifest_of(optional)["version"], manifest["optional"][optional]):
			return "optional module '%s' is present but incompatible" % optional
	for other in ids():
		if other == id or not is_enabled(other):
			continue
		if manifest["conflicts"].has(other) or _records[other]["manifest"]["conflicts"].has(id):
			return "conflicts with enabled module '%s'" % other
	return _remote_problem(manifest)


func _dependency_problem(dependency: String, constraint: String) -> String:
	if not _records.has(dependency):
		return "requires missing module '%s'" % dependency
	var version: String = _records[dependency]["manifest"].get("version", "")
	if not Semver.satisfies(version, constraint):
		return "requires '%s' %s, found %s" % [dependency, constraint, version]
	if not is_enabled(dependency):
		return "requires '%s' which is %s" % [dependency, state_of(dependency)]
	return ""


func _remote_problem(manifest: Dictionary) -> String:
	if _remote == null:
		return ""
	for needed in manifest["remote"]:
		if not _remote.has(needed):
			return "needs '%s' on the %s" % [needed, "server" if side == "client" else "client"]
		if not Semver.satisfies(str(_remote[needed]), manifest["remote"][needed]):
			return "needs '%s' %s, other side has %s" % [needed, manifest["remote"][needed], _remote[needed]]
	return ""


func _succeeded(result: Variant) -> bool:
	if typeof(result) == TYPE_BOOL:
		return result
	if typeof(result) == TYPE_DICTIONARY:
		return bool(result.get("ok", false))
	return result == null


func _error_text(result: Variant) -> String:
	if typeof(result) == TYPE_DICTIONARY:
		return str(result.get("error", "unspecified"))
	return str(result) if typeof(result) == TYPE_STRING else "unspecified"
