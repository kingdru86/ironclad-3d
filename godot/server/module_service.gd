extends RefCounted
## Server module service: loads optional modules, routes their HTTP requests
## and reports their state. It owns no game or account logic.
##
## Catalog: a JSON array of manifest paths. HTTP_MODULE_CATALOG overrides the
## default res://modules/catalog.json; an empty value turns every module off.
## Settings overrides come from MODULE_CONFIG (a JSON file {module-id: {...}}).
## A module that is invalid, incompatible, misconfigured or failing is skipped
## and reported; it never prevents the server from starting.

const Host := preload("res://modkit/host.gd")
const StateStore := preload("res://modkit/state_store.gd")
const DocumentStore := preload("res://module_document_store.gd")

const CORE_API := 1
const DEFAULT_CATALOG := "res://modules/catalog.json"
const DEFAULT_REQUEST_BYTES := 60000
## URL prefixes owned by the core. A module may not claim them or anything inside them.
const RESERVED_PREFIXES := [
	"/v1/auth/", "/v1/admin/", "/v1/profile", "/v1/friends", "/v1/characters", "/v1/permissions", "/v1/modules",
]

var host: Host
var data_dir: String = ""
var repository: Variant = null
var load_errors: Array = []

## Services every module may rely on, registered by the core under owner "core".
var core_services: Dictionary = {}


## Wraps a module provider so both the legacy contract (initialize/handle) and
## the lifecycle contract (module_start/module_stop/module_migrate) work.
class Adapter:
	extends RefCounted
	var provider: Object
	var data_dir: String
	var repository: Variant

	func _init(target: Object, root: String, database: Variant) -> void:
		provider = target
		data_dir = root
		repository = database

	func module_start(context: Dictionary) -> Variant:
		if provider.has_method("module_start"):
			# Lifecycle modules may keep documents too: they find the store in context["documents"].
			var documents := DocumentStore.new()
			var with_documents: Dictionary = context.duplicate()
			if documents.configure(context["id"], data_dir, repository):
				with_documents["documents"] = documents
			return provider.call("module_start", with_documents)
		if not provider.has_method("initialize"):
			return true  # stateless module: it only answers requests
		var store := DocumentStore.new()
		if not store.configure(context["id"], data_dir, repository):
			return "document storage could not be prepared"
		return provider.call("initialize", data_dir, store)

	func module_stop(context: Dictionary) -> void:
		if provider.has_method("module_stop"):
			provider.call("module_stop", context)

	func module_migrate(step: String, context: Dictionary) -> Variant:
		return provider.call("module_migrate", step, context) if provider.has_method("module_migrate") else "no migration hook"

	func has_handler() -> bool:
		return provider.has_method("handle")

	## A module that crashes or answers with a malformed reply produces a clean 500
	## instead of taking the connection down.
	func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
		var reply: Variant = provider.call("handle", method, endpoint, body, context)
		if typeof(reply) != TYPE_DICTIONARY or typeof(reply.get("code", null)) != TYPE_INT or typeof(reply.get("body", null)) != TYPE_DICTIONARY:
			return {"code": 500, "body": {"ok": false, "error": "This feature failed. Try again later."}}
		var code: int = reply["code"]
		if code < 200 or code > 599:
			return {"code": 500, "body": {"ok": false, "error": "This feature failed. Try again later."}}
		return reply


## Starts with an empty host so lookups are safe before start() (tests, tools).
func _init() -> void:
	host = Host.new("server", CORE_API)


func start(data_directory: String, database: Variant = null) -> void:
	data_dir = data_directory
	repository = database
	host = Host.new("server", CORE_API, StateStore.new(data_dir.path_join("modules_state.json")))
	host.data_root = data_dir.path_join("modules")
	host.loader = _load_provider
	host.config_overrides = _read_json_file(OS.get_environment("MODULE_CONFIG"), {})
	for name in core_services:
		host.services.register("core", name, core_services[name])
	_register_catalog()
	host.enable_all()
	for row in host.report():
		if row["state"] != "enabled":
			push_warning("module %s is %s: %s" % [row["id"], row["state"], row["reason"]])


## The module that serves `endpoint`, or "" when no registered module claims it.
func module_for(endpoint: String) -> String:
	for id in host.ids():
		var prefix: String = host.manifest_of(id).get("routes", {}).get("prefix", "")
		if not prefix.is_empty() and endpoint.begins_with(prefix):
			return id
	return ""


func body_limit_for(endpoint: String) -> int:
	var id: String = module_for(endpoint)
	if id.is_empty():
		return DEFAULT_REQUEST_BYTES
	return int(host.manifest_of(id)["routes"]["max_request_bytes"])


## Handles an authenticated request for a module route.
func handle(id: String, method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not host.is_enabled(id):
		return {"code": 404, "body": {"ok": false, "error": "This feature is not available.", "module": id}}
	var adapter: Adapter = host.provider_of(id)
	if adapter == null or not adapter.has_handler():
		return {"code": 404, "body": {"ok": false, "error": "Not found."}}
	context["services"] = host.services
	context["events"] = host.events
	return adapter.handle(method, endpoint, body, context)


## Public view: ids, versions and states only.
func public_report() -> Dictionary:
	var rows: Array = []
	for row in host.report():
		rows.append({"id": row["id"], "version": row["version"], "state": row["state"]})
	return {"ok": true, "core_api": CORE_API, "modules": rows}


## Operator view with reasons.
func admin_report() -> Dictionary:
	return {"ok": true, "core_api": CORE_API, "modules": host.report(), "errors": load_errors}


func set_enabled(id: String, enabled: bool) -> bool:
	return host.enable(id) if enabled else host.disable(id)


func _load_provider(manifest: Dictionary) -> Object:
	if manifest["entrypoint"].is_empty():
		return null
	var script: Variant = load(manifest["entrypoint"])
	if script == null or not script is GDScript:
		return null
	var provider: Object = script.new()
	if not provider.has_method("handle") and not provider.has_method("module_start"):
		return null
	return Adapter.new(provider, data_dir, repository)


func _register_catalog() -> void:
	var catalog: String = OS.get_environment("HTTP_MODULE_CATALOG") if OS.has_environment("HTTP_MODULE_CATALOG") else DEFAULT_CATALOG
	if catalog.is_empty():
		return
	var sources: Variant = _read_json_file(catalog, [])
	if typeof(sources) != TYPE_ARRAY:
		load_errors.append("catalog is not a list")
		return
	for source in sources:
		var raw: Variant = _read_json_file(str(source), null)
		if raw == null:
			load_errors.append("cannot read manifest %s" % source)
			continue
		var base: String = str(source).get_base_dir()
		var result: Dictionary = host.register(_resolve_relative_entrypoint(raw, base), base)
		if not result["ok"]:
			load_errors.append("%s: %s" % [source, "; ".join(result["errors"])])
			continue
		var conflict: String = _route_conflict(result["id"])
		if not conflict.is_empty():
			host.unregister(result["id"])
			load_errors.append("%s: %s" % [source, conflict])


## Why `id` may not serve its route prefix ("" when it may): core-owned or already taken.
func _route_conflict(id: String) -> String:
	var prefix: String = host.manifest_of(id).get("routes", {}).get("prefix", "")
	if prefix.is_empty():
		return ""
	for reserved in RESERVED_PREFIXES:
		if prefix.begins_with(reserved) or reserved.begins_with(prefix):
			return "route prefix %s overlaps the core route %s" % [prefix, reserved]
	for other in host.ids():
		var taken: String = host.manifest_of(other).get("routes", {}).get("prefix", "")
		if other != id and not taken.is_empty() and (taken.begins_with(prefix) or prefix.begins_with(taken)):
			return "route prefix %s overlaps module %s" % [prefix, other]
	return ""


## Older manifests wrote `"entrypoint": "server.gd"`; make that a res:// path.
func _resolve_relative_entrypoint(raw: Variant, base: String) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return raw
	var entry: Variant = raw.get("entrypoint", "")
	if typeof(entry) == TYPE_STRING and not entry.is_empty() and entry.is_valid_filename():
		raw["entrypoint"] = base.path_join(entry)
	return raw


func _read_json_file(path: String, fallback: Variant) -> Variant:
	if path.is_empty() or not FileAccess.file_exists(path):
		return fallback
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed != null else fallback
