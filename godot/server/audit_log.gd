extends RefCounted

## Append-only log of administrative actions, one JSON object per line.
##
## It is kept next to the account data, rotates once when it passes MAX_BYTES (one
## previous file is kept) and never stores passwords, tokens or recovery codes.

const MAX_BYTES := 5000000
const MAX_TEXT := 200
const MAX_READ := 200

var path := ""


func configure(directory: String) -> void:
	path = directory.path_join("audit.jsonl")


## Returns false when the entry could not be written. Callers must then refuse to
## apply the change, so nothing administrative happens without a record.
func record(actor: String, action: String, target := "", detail := {}, address := "") -> bool:
	if path.is_empty():
		return false
	_rotate_if_needed()
	var entry := {
		"at": int(Time.get_unix_time_from_system()),
		"actor": _short(actor),
		"action": _short(action),
		"target": _short(target),
		"detail": _clean_detail(detail),
		"ip": _short(address),
	}
	var file := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if file == null:
		return false
	file.seek_end()
	file.store_line(JSON.stringify(entry))
	file.flush()
	var written := file.get_error() == OK
	file.close()
	return written


## Newest entries first.
func recent(limit: int) -> Array:
	var entries: Array = []
	if path.is_empty() or not FileAccess.file_exists(path):
		return entries
	var lines := FileAccess.get_file_as_string(path).split("\n", false)
	var count := clampi(limit, 1, MAX_READ)
	for index in range(lines.size() - 1, -1, -1):
		var parsed = JSON.parse_string(lines[index])
		if parsed is Dictionary:
			entries.append(parsed)
		if entries.size() >= count:
			break
	return entries


func _rotate_if_needed() -> void:
	if not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	var size := file.get_length() if file != null else 0
	if size < MAX_BYTES:
		return
	var previous := path.get_basename() + ".1.jsonl"
	if FileAccess.file_exists(previous):
		DirAccess.remove_absolute(previous)
	DirAccess.rename_absolute(path, previous)


func _clean_detail(detail: Dictionary) -> Dictionary:
	var cleaned := {}
	for key in detail:
		cleaned[_short(str(key))] = _short(str(detail[key]))
	return cleaned


func _short(value: String) -> String:
	var text := ""
	for character in value.substr(0, MAX_TEXT):
		var code: int = character.unicode_at(0)
		text += character if code >= 32 and code != 127 else " "
	return text
