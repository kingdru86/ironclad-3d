extends RefCounted
## Per-module configuration: manifest defaults overlaid with operator overrides.
##
## Overrides live outside the module (a config.json next to the manifest or an
## operator supplied file), so a module can be updated without losing settings.
## Unknown keys and wrongly typed values are rejected with a readable error and
## the module is not started with a half-valid configuration.


## Returns {"ok": bool, "config": Dictionary, "errors": Array}.
static func resolve(manifest: Dictionary, overrides: Dictionary) -> Dictionary:
	var defaults: Dictionary = manifest["config"]["defaults"]
	var schema: Dictionary = manifest["config"]["schema"]
	var merged: Dictionary = defaults.duplicate(true)
	var errors: Array = []
	if defaults.is_empty() and schema.is_empty():
		# Older manifests declare no settings; accept the operator's file as written.
		return {"ok": true, "config": overrides.duplicate(true), "errors": errors}
	for key in overrides:
		if not defaults.has(key) and not schema.has(key):
			errors.append("unknown setting '%s'" % key)
			continue
		merged[key] = overrides[key]
	for key in schema:
		if not merged.has(key):
			continue
		var coerced: Variant = _coerce(merged[key], schema[key])
		if coerced == null:
			errors.append("setting '%s' must be %s" % [key, schema[key]])
		else:
			merged[key] = coerced
	return {"ok": errors.is_empty(), "config": merged, "errors": errors}


static func _coerce(value: Variant, expected: String) -> Variant:
	match expected:
		"int":
			if typeof(value) == TYPE_INT:
				return value
			if typeof(value) == TYPE_FLOAT and value == floor(value):
				return int(value)
		"float":
			if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
				return float(value)
		"bool":
			if typeof(value) == TYPE_BOOL:
				return value
		"string":
			if typeof(value) == TYPE_STRING:
				return value
		"array":
			if typeof(value) == TYPE_ARRAY:
				return value
		"dictionary":
			if typeof(value) == TYPE_DICTIONARY:
				return value
	return null
