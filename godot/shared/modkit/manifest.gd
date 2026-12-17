extends RefCounted
## Module manifest schema v2, plus a reader for the two legacy dialects.
##
## Schema v2 (all keys except id and version are optional):
##   manifest_version  2
##   id                lowercase letters, digits and dashes, 2..41 chars
##   name              human readable title
##   version           "major.minor.patch"
##   core_api          {"min": 1, "max": 1}  core API range the module supports
##   requires          {"module-id": "constraint"}  hard dependencies
##   optional          {"module-id": "constraint"}  used when present
##   conflicts         ["module-id"]  cannot be enabled together
##   provides          ["service.name"]  services this module registers
##   uses              ["service.name"]  services it consumes when available
##   entrypoint        "res://..." script for the side being loaded
##   config            {"defaults": {...}, "schema": {"key": "int|float|bool|string|array|dictionary"}}
##   migrations        ["001_init", ...] ordered, unique step ids
##   migration_namespace  storage namespace owned by the module
##   routes            {"prefix": "/v1/x/", "max_request_bytes": 60000..1000000}  (server)
##   remote            {"module-id": "constraint"}  modules the other side must have
##   capabilities      free-form feature tags
##
## Legacy keys are mapped automatically: dependencies, core_api (int),
## core_api_min/max, client_entrypoint, server_entrypoint, route_prefix,
## max_request_bytes, config_path.

const Semver := preload("res://modkit/semver.gd")

const CONFIG_TYPES := ["int", "float", "bool", "string", "array", "dictionary"]
const MIN_REQUEST_BYTES := 60000
const MAX_REQUEST_BYTES := 1000000


## Normalizes `raw` for `side` ("client" or "server").
## Returns {"ok": bool, "manifest": Dictionary, "errors": Array[String]}.
static func normalize(raw: Variant, side: String) -> Dictionary:
	var errors: Array = []
	if typeof(raw) != TYPE_DICTIONARY:
		return _result({}, ["manifest must be a JSON object"])
	var source: Dictionary = raw
	var manifest: Dictionary = {"manifest_version": 2}

	manifest["id"] = _read_id(source, errors)
	manifest["name"] = str(source.get("name", manifest["id"]))
	manifest["version"] = _read_version(source, errors)
	manifest["core_api"] = _read_core_api(source, errors)
	manifest["requires"] = _read_constraints(source, "requires", "dependencies", errors)
	manifest["optional"] = _read_constraints(source, "optional", "", errors)
	manifest["remote"] = _read_constraints(source, "remote", "", errors)
	manifest["conflicts"] = _read_string_list(source, "conflicts", errors)
	manifest["provides"] = _read_string_list(source, "provides", errors)
	manifest["uses"] = _read_string_list(source, "uses", errors)
	manifest["capabilities"] = _read_string_list(source, "capabilities", errors)
	manifest["entrypoint"] = _read_entrypoint(source, side, errors)
	manifest["config"] = _read_config(source, errors)
	manifest["migrations"] = _read_migrations(source, errors)
	manifest["migration_namespace"] = str(source.get("migration_namespace", str(manifest["id"]).replace("-", "_")))
	manifest["routes"] = _read_routes(source, errors)

	if manifest["requires"].has(manifest["id"]) or manifest["conflicts"].has(manifest["id"]):
		errors.append("a module cannot depend on or conflict with itself")
	return _result(manifest, errors)


static func _result(manifest: Dictionary, errors: Array) -> Dictionary:
	return {"ok": errors.is_empty(), "manifest": manifest, "errors": errors}


static func valid_id(value: Variant) -> bool:
	if typeof(value) != TYPE_STRING:
		return false
	var text: String = value
	if text.length() < 2 or text.length() > 41:
		return false
	var allowed := RegEx.new()
	allowed.compile("^[a-z][a-z0-9-]*[a-z0-9]$")
	return allowed.search(text) != null


static func _read_id(source: Dictionary, errors: Array) -> String:
	var value: Variant = source.get("id", "")
	if not valid_id(value):
		errors.append("id must be 2-41 lowercase letters, digits or dashes")
		return ""
	return value


static func _read_version(source: Dictionary, errors: Array) -> String:
	var value: Variant = source.get("version", "")
	if not Semver.is_valid(value):
		errors.append("version must look like 1.2.3")
		return ""
	return value


static func _read_core_api(source: Dictionary, errors: Array) -> Dictionary:
	var minimum: Variant = 1
	var maximum: Variant = 1
	var declared: Variant = source.get("core_api", null)
	if typeof(declared) == TYPE_DICTIONARY:
		minimum = declared.get("min", 1)
		maximum = declared.get("max", minimum)
	elif declared != null:
		minimum = declared
		maximum = declared
	minimum = source.get("core_api_min", minimum)
	maximum = source.get("core_api_max", maximum)
	if not _is_whole(minimum) or not _is_whole(maximum) or int(minimum) < 1 or int(maximum) < int(minimum):
		errors.append("core_api must be whole numbers with 1 <= min <= max")
		return {"min": 1, "max": 1}
	return {"min": int(minimum), "max": int(maximum)}


static func _is_whole(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and value == floor(value))


static func _read_constraints(source: Dictionary, key: String, legacy_key: String, errors: Array) -> Dictionary:
	var result: Dictionary = {}
	var value: Variant = source.get(key, null)
	if value == null and not legacy_key.is_empty():
		value = source.get(legacy_key, null)
	if value == null:
		return result
	if typeof(value) == TYPE_ARRAY:
		for item in value:
			if not valid_id(item):
				errors.append("%s lists an invalid module id" % key)
			else:
				result[item] = "*"
		return result
	if typeof(value) != TYPE_DICTIONARY:
		errors.append("%s must be an object or a list of ids" % key)
		return result
	for id in value:
		if not valid_id(id) or not Semver.is_valid_constraint(value[id]):
			errors.append("%s has an invalid entry for '%s'" % [key, id])
		else:
			result[id] = value[id]
	return result


static func _read_string_list(source: Dictionary, key: String, errors: Array) -> Array:
	var value: Variant = source.get(key, [])
	var result: Array = []
	if typeof(value) != TYPE_ARRAY:
		errors.append("%s must be a list" % key)
		return result
	for item in value:
		if typeof(item) != TYPE_STRING or String(item).is_empty() or String(item).length() > 64:
			errors.append("%s contains an invalid entry" % key)
		elif not result.has(item):
			result.append(item)
	return result


static func _read_entrypoint(source: Dictionary, side: String, errors: Array) -> String:
	var value: Variant = source.get("entrypoint", source.get("%s_entrypoint" % side, ""))
	if typeof(value) != TYPE_STRING:
		errors.append("entrypoint must be a string")
		return ""
	var path: String = value
	if not path.is_empty() and (not path.begins_with("res://") or path.contains("..")):
		errors.append("entrypoint must be a res:// path without '..'")
		return ""
	return path


static func _read_config(source: Dictionary, errors: Array) -> Dictionary:
	var declared: Variant = source.get("config", {})
	var result: Dictionary = {"defaults": {}, "schema": {}}
	if typeof(declared) != TYPE_DICTIONARY:
		errors.append("config must be an object")
		return result
	var defaults: Variant = declared.get("defaults", {})
	var schema: Variant = declared.get("schema", {})
	if typeof(defaults) != TYPE_DICTIONARY or typeof(schema) != TYPE_DICTIONARY:
		errors.append("config.defaults and config.schema must be objects")
		return result
	for key in schema:
		if not CONFIG_TYPES.has(schema[key]):
			errors.append("config.schema.%s has an unknown type" % key)
	result["defaults"] = defaults
	result["schema"] = schema
	return result


static func _read_migrations(source: Dictionary, errors: Array) -> Array:
	var steps: Array = _read_string_list(source, "migrations", errors)
	var allowed := RegEx.new()
	allowed.compile("^[a-z0-9_]+$")
	for step in steps:
		if allowed.search(step) == null:
			errors.append("migration id '%s' may only use a-z, 0-9 and _" % step)
	return steps


static func _read_routes(source: Dictionary, errors: Array) -> Dictionary:
	var declared: Variant = source.get("routes", {})
	var prefix: Variant = source.get("route_prefix", "")
	var limit: Variant = source.get("max_request_bytes", MIN_REQUEST_BYTES)
	if typeof(declared) == TYPE_DICTIONARY:
		prefix = declared.get("prefix", prefix)
		limit = declared.get("max_request_bytes", limit)
	if typeof(prefix) != TYPE_STRING:
		errors.append("route prefix must be a string")
		return {"prefix": "", "max_request_bytes": MIN_REQUEST_BYTES}
	var text: String = prefix
	if not text.is_empty() and (not text.begins_with("/v1/") or not text.ends_with("/") or text.contains("..")):
		errors.append("route prefix must start with /v1/ and end with /")
		text = ""
	if not _is_whole(limit) or int(limit) < MIN_REQUEST_BYTES or int(limit) > MAX_REQUEST_BYTES:
		errors.append("max_request_bytes must be %d..%d" % [MIN_REQUEST_BYTES, MAX_REQUEST_BYTES])
		limit = MIN_REQUEST_BYTES
	return {"prefix": text, "max_request_bytes": int(limit)}
