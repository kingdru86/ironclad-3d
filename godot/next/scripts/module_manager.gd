class_name ModuleManager
extends RefCounted

## Client module manager. A thin, stable API over the shared module kernel
## (res://modkit): manifest checking, version and dependency resolution,
## lifecycle, settings and compatibility with the server's modules all live
## in the kernel host; this class adds the client-only parts (UI slots, the
## legacy provider hooks and the application event bus).
##
## Provider hooks (all optional): module_enable(manager) -> bool,
## module_disable(manager) -> bool, module_migrate(manager, pending_files) -> bool.

const EventBusType = preload("res://scripts/event_bus.gd")
const HostType = preload("res://modkit/host.gd")
const StateStoreType = preload("res://modkit/state_store.gd")
const CORE_API_VERSION := 1

signal module_changed(id: String, state: String)
signal module_error(id: String, reason: String)

var event_bus
var ui_factories: Dictionary = {}
var host: HostType

## {id: {manifest, provider, state, error, config}} view kept for existing callers. It is built
## fresh on every read (manifests and configs included), so per-frame code should use
## provider_of(id) or enabled_provider(id) instead.
var modules: Dictionary:
	get:
		return _modules_view()

var _raw_manifests: Dictionary = {}
var _providers: Dictionary = {}
var _source_paths: Dictionary = {}
var _config_overrides: Dictionary = {}


## Bridges a client provider (module_enable/module_disable hooks) to the kernel.
class Adapter:
	extends RefCounted
	var provider: Object
	var _owner: WeakRef

	func _init(target: Object, owner: Object) -> void:
		provider = target
		_owner = weakref(owner)  # weak: the manager owns the adapter, not the reverse

	func module_start(_context: Dictionary) -> Variant:
		if provider != null and provider.has_method("module_enable"):
			var result: Variant = provider.module_enable(_owner.get_ref())
			if result is bool and not result:
				return "provider_enable_failed"
		return true

	func module_stop(context: Dictionary) -> void:
		if provider != null and provider.has_method("module_disable"):
			provider.module_disable(_owner.get_ref())
		_owner.get_ref().drop_ui(context["id"])


func _init(bus = null) -> void:
	event_bus = bus if bus != null else EventBusType.new()
	host = HostType.new("client", CORE_API_VERSION, StateStoreType.new())
	host.loader = _load_provider
	host.on_state_change = _on_state_change


## Keeps operator on/off choices between launches (off by default so tests stay isolated).
func persist_state(path: String) -> void:
	host.state_store = StateStoreType.new(path)


func register_manifest(manifest: Dictionary, provider: Object = null, source_path: String = "") -> bool:
	var base: String = source_path.get_base_dir() if not source_path.is_empty() else ""
	var result: Dictionary = host.register(manifest, base)
	if not result["ok"]:
		module_error.emit(str(manifest.get("id", "")), "; ".join(result["errors"]))
		return false
	var id: String = result["id"]
	var api: Dictionary = host.manifest_of(id)["core_api"]
	if CORE_API_VERSION < api["min"] or CORE_API_VERSION > api["max"]:
		host.unregister(id)
		module_error.emit(id, "incompatible_core_api")
		return false
	_raw_manifests[id] = manifest.duplicate(true)
	_providers[id] = provider
	_source_paths[id] = source_path
	return true


func discover_manifest(path: String, provider: Object = null) -> bool:
	if not FileAccess.file_exists(path):
		module_error.emit(path, "manifest_not_found")
		return false
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not manifest is Dictionary:
		module_error.emit(path, "manifest_invalid_json")
		return false
	return register_manifest(manifest, provider, path)


func discover_catalog(path: String, providers: Dictionary = {}) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var catalog: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not catalog is Array:
		return 0
	var loaded: int = 0
	for manifest_path in catalog:
		var manifest_file: String = str(manifest_path)
		var id: String = manifest_file.get_base_dir().get_file()
		if discover_manifest(manifest_file, providers.get(id, null)):
			loaded += 1
	return loaded


## Discovers the catalog, loads settings and starts every module that can start.
## Returns true only when all of them started; the ones that could not are
## reported through get_state/get_error and never stop the rest.
func initialize_catalog(path: String, providers: Dictionary = {}) -> bool:
	if discover_catalog(path, providers) == 0:
		return false
	for id in host.ids():
		load_config(id)
		run_migrations(id)
	return enable_all()


func enable(id: String) -> bool:
	return host.enable(id)


## Refuses while another running module depends on `id`, so nothing is left half working.
func disable(id: String) -> bool:
	if not host.has_module(id) or not host.dependents_of(id).is_empty():
		return false
	return host.disable(id)


func enable_all() -> bool:
	host.enable_all()
	for id in host.ids():
		if not host.is_enabled(id):
			return false
	return true


## A module's provider (or null), whatever its state. Cheap: safe to call every frame.
func provider_of(id: String) -> Object:
	return _providers.get(id, null)


## A module's provider while it is enabled, else null. Cheap: safe to call every frame.
func enabled_provider(id: String) -> Object:
	return _providers.get(id, null) if get_state(id) == "enabled" else null


func get_state(id: String) -> String:
	var state: String = host.state_of(id)
	return "missing" if state == "absent" else state


func get_error(id: String) -> String:
	return host.reason_of(id)


func list_modules() -> Array:
	var result: Array = []
	for id in host.ids():
		var manifest: Dictionary = host.manifest_of(id)
		result.append({
			"id": id, "version": manifest.get("version", ""), "state": get_state(id), "error": get_error(id),
			"dependencies": manifest.get("requires", {}).keys(), "capabilities": manifest.get("capabilities", []),
		})
	return result


func get_manifest(id: String) -> Dictionary:
	return _raw_manifests.get(id, {}).duplicate(true)


func get_entrypoint(id: String, side: String = "client") -> Script:
	if not _raw_manifests.has(id) or side not in ["client", "server"]:
		return null
	var path: String = str(_raw_manifests[id].get("%s_entrypoint" % side, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var script: Variant = load(path)
	return script if script is Script else null


func set_config(id: String, values: Dictionary) -> bool:
	if not host.has_module(id):
		return false
	_config_overrides[id] = values.duplicate(true)
	host.config_overrides[id] = values.duplicate(true)
	return true


func get_config(id: String) -> Dictionary:
	var running: Dictionary = host.config_of(id)
	return running if not running.is_empty() else _config_overrides.get(id, {}).duplicate(true)


## Reads config.json next to the manifest (or the manifest's config_path).
func load_config(id: String) -> bool:
	if not host.has_module(id):
		return false
	var manifest: Dictionary = _raw_manifests.get(id, {})
	var path: String = str(manifest.get("config_path", ""))
	if path.is_empty() and not _source_paths.get(id, "").is_empty():
		path = str(_source_paths[id]).get_base_dir() + "/config.json"
	if path.is_empty() or not FileAccess.file_exists(path):
		return true
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not value is Dictionary:
		module_error.emit(id, "config_invalid")
		return false
	return set_config(id, value)


func migration_files(id: String) -> Array:
	if not _raw_manifests.has(id):
		return []
	var path: String = str(_raw_manifests[id].get("migration_path", ""))
	if path.is_empty() and not _source_paths.get(id, "").is_empty():
		path = str(_source_paths[id]).get_base_dir() + "/migrations"
	if path.is_empty() or not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		return []
	var files: Array = []
	var dir := DirAccess.open(path)
	if dir != null:
		for file_name in dir.get_files():
			if file_name.ends_with(".sql"):
				files.append(path + "/" + file_name)
	files.sort()
	return files


## Announces pending SQL files and lets a provider apply them (legacy hook).
func run_migrations(id: String, applied: Array = []) -> bool:
	if not host.has_module(id):
		return false
	var pending: Array = migration_files(id).filter(func(file: String) -> bool: return not applied.has(file))
	var provider: Variant = _providers.get(id, null)
	if provider != null and provider.has_method("module_migrate"):
		var result: Variant = provider.module_migrate(self, pending)
		if result is bool and not result:
			module_error.emit(id, "migration_failed")
			return false
	event_bus.publish("module.migrations_ready", {"id": id, "files": pending})
	return true


## Compares this client's modules with the server's /v1/modules report.
## Client modules whose `remote` requirements the server cannot meet are
## blocked (their UI disappears) instead of failing at use time.
func apply_server_report(report: Dictionary) -> void:
	var available: Dictionary = {}
	for row in report.get("modules", []):
		if row is Dictionary and row.get("state", "") == "enabled":
			available[str(row.get("id", ""))] = str(row.get("version", ""))
	host.set_remote_modules(available)


## Forgets what the server reported (offline, or a different server).
func clear_server_report() -> void:
	host.set_remote_modules(null)


func register_ui(owner: String, slot: String, factory: Callable) -> bool:
	if not host.has_module(owner) or ui_factories.has(slot) or not factory.is_valid():
		return false
	ui_factories[slot] = {"owner": owner, "factory": factory}
	return true


## True when an enabled module supplies this UI slot.
func has_ui(slot: String) -> bool:
	return ui_factories.has(slot) and get_state(ui_factories[slot].owner) == "enabled"


func build_ui(slot: String, context: Dictionary):
	if not ui_factories.has(slot):
		return null
	var item: Dictionary = ui_factories[slot]
	if get_state(item.owner) != "enabled":
		return null
	return item.factory.call(context)


## The UI slots whose names start with `prefix` that enabled modules supply, in name order. Lets
## any number of modules fill one kind of slot (for example "hud.menu.<module id>").
func ui_slots(prefix: String) -> Array:
	var names: Array = ui_factories.keys().filter(func(slot: String) -> bool: return slot.begins_with(prefix) and has_ui(slot))
	names.sort()
	return names


## Removes the UI slots a module registered. Called when it stops.
func drop_ui(owner: String) -> void:
	for slot in ui_factories.keys():
		if ui_factories[slot].owner == owner:
			ui_factories.erase(slot)


func _load_provider(manifest: Dictionary) -> Object:
	var id: String = manifest["id"]
	var provider: Object = _providers.get(id, null)
	if provider == null and not manifest["entrypoint"].is_empty():
		var script: Script = get_entrypoint(id, "client")
		if script == null:
			return null
		provider = script.new()
		_providers[id] = provider
	return Adapter.new(provider, self)


func _on_state_change(id: String, state: String, reason: String) -> void:
	module_changed.emit(id, state)
	if state == "failed" or state == "blocked":
		module_error.emit(id, reason)
	if state == "enabled":
		event_bus.publish("module.enabled", {"id": id, "version": host.manifest_of(id).get("version", "")})
	elif state == "disabled":
		event_bus.publish("module.disabled", {"id": id})


func _modules_view() -> Dictionary:
	var view: Dictionary = {}
	for id in host.ids():
		view[id] = {
			"manifest": get_manifest(id), "provider": _providers.get(id, null),
			"state": get_state(id), "error": get_error(id), "config": get_config(id),
		}
	return view
