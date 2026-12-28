extends RefCounted
## The 2.5D arena server's save files: one JSON record per player in DATA_DIR.

var directory = OS.get_environment("DATA_DIR") if OS.has_environment("DATA_DIR") else "user://"
var records = {}

func open() -> bool:
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return false
	var path = directory.path_join("pilots.json")
	if FileAccess.file_exists(path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary:
			return false
		records = parsed
	return true

func save(key, player) -> bool:
	var path = directory.path_join("pilots.json")
	records[key] = [player.zone, player.pos.x, player.pos.y, player.hp, player.scrap]
	if player.zone==0:
		records[key].append(preload("res://shared/world.gd").SIZE)
	var file = FileAccess.open(path+".tmp", FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify(records))
	file.flush()
	var ok = file.get_error() == OK
	file.close()
	return ok and DirAccess.rename_absolute(path+".tmp", path) == OK
