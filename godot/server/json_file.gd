extends RefCounted
## Crash-safe JSON files for the file storage backend.
##
## write() never leaves a half-written file at the real path: it writes "<path>.tmp", copies the
## previous good file to "<path>.bak", then renames the temporary file over the real one.
## read() returns the file's data; if the file is missing it reports that, and if it is
## unreadable or not a JSON object it falls back to "<path>.bak" and says so, but only when the
## caller allows it (`use_backup`). Account data does not allow it unless the operator sets
## AUTH_RECOVER_FROM_BACKUP=1, because the backup is one save older and could bring back a
## session that was revoked in that last save.


## Reads a JSON object. Returns {"ok", "exists", "data", "recovered"}:
## - ok false: the file (and, when allowed, its backup) could not be read as a JSON object.
## - exists false (with ok true): there is no file and no backup, which is a normal first start.
## - recovered true: the file was damaged and the data comes from the backup.
static func read(path: String, use_backup := true) -> Dictionary:
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"):
		return {"ok": true, "exists": false, "data": {}, "recovered": false}
	var main := _parse(path)
	if main.ok:
		return {"ok": true, "exists": true, "data": main.data, "recovered": false}
	var backup := _parse(path + ".bak") if use_backup else {"ok": false}
	if backup.ok:
		push_error("%s was unreadable; using its backup." % path)
		return {"ok": true, "exists": true, "data": backup.data, "recovered": true}
	return {"ok": false, "exists": true, "data": {}, "recovered": false}


## Saves `data` as JSON. False when any step failed; the previous file is then still in place.
static func write(path: String, data: Dictionary) -> bool:
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.flush()
	var written := file.get_error() == OK
	file.close()
	if not written:
		DirAccess.remove_absolute(temporary)
		return false
	# Keep the last good copy only when the current file really is readable.
	if _parse(path).ok:
		DirAccess.copy_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(temporary, path) == OK


static func _parse(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or not parser.data is Dictionary:
		return {"ok": false}
	return {"ok": true, "data": parser.data}
