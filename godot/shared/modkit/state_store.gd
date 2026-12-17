extends RefCounted
## Persistent module bookkeeping, kept apart from module data.
##
## Records, per module id: whether the operator enabled it, the last version
## that ran, and which migration steps were applied. Entries are never deleted
## when a module is removed, so reinstalling it later resumes where it stopped
## and no player data is orphaned or replayed.

const SCHEMA := 1

var _path: String
var _modules: Dictionary = {}


## `path` is a user:// or absolute file path; an empty path keeps state in memory.
func _init(path: String = "") -> void:
	_path = path
	_load()


func is_enabled(id: String) -> bool:
	return bool(_modules.get(id, {}).get("enabled", true))


func installed_version(id: String) -> String:
	return str(_modules.get(id, {}).get("version", ""))


func applied_migrations(id: String) -> Array:
	return _modules.get(id, {}).get("migrations", []).duplicate()


func known_ids() -> Array:
	return _modules.keys()


func set_enabled(id: String, enabled: bool) -> bool:
	return _update(id, "enabled", enabled)


func set_version(id: String, version: String) -> bool:
	return _update(id, "version", version)


func add_migration(id: String, step: String) -> bool:
	var steps: Array = applied_migrations(id)
	if not steps.has(step):
		steps.append(step)
	return _update(id, "migrations", steps)


func _update(id: String, key: String, value: Variant) -> bool:
	var entry: Dictionary = _modules.get(id, {"enabled": true, "version": "", "migrations": []})
	var previous: Dictionary = _modules.duplicate(true)
	entry[key] = value
	_modules[id] = entry
	if _save():
		return true
	_modules = previous
	return false


func _load() -> void:
	if _path.is_empty() or not FileAccess.file_exists(_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
	if typeof(parsed) == TYPE_DICTIONARY and typeof(parsed.get("modules", null)) == TYPE_DICTIONARY:
		_modules = parsed["modules"]


## Writes to a temporary file first so a crash never leaves a torn state file.
func _save() -> bool:
	if _path.is_empty():
		return true
	var temporary: String = _path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"schema": SCHEMA, "modules": _modules}, "\t"))
	file.close()
	return DirAccess.rename_absolute(temporary, _path) == OK
