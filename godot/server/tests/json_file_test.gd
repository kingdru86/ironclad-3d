extends SceneTree
## The file backend's JSON helper: first start, normal save, a damaged file recovered from the
## backup, both files damaged, a wrong JSON type and a failed write leaving the old file alone.

const JsonFile = preload("res://json_file.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	var folder := OS.get_environment("AUTH_TEST_DIR")
	if folder.is_empty():
		printerr("AUTH_TEST_DIR required")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("sample.json")
	for suffix in ["", ".tmp", ".bak"]:
		DirAccess.remove_absolute(path + suffix)

	var first := JsonFile.read(path)
	check(first.ok and not first.exists, "a missing file is a normal first start")

	check(JsonFile.write(path, {"v": "1"}), "first save works")
	check(JsonFile.read(path).data == {"v": "1"}, "first save reads back")
	check(not FileAccess.file_exists(path + ".bak"), "no backup yet: there was nothing to keep")
	check(JsonFile.write(path, {"v": "2"}), "second save works")
	check(JsonFile.read(path).data == {"v": "2"} and JsonFile.read(path).recovered == false, "second save reads back")
	check(JsonFile.read(path + ".bak").data == {"v": "1"}, "the backup holds the previous good file")

	var damaged := FileAccess.open(path, FileAccess.WRITE)
	damaged.store_string('{"v": "3", "broken')
	damaged.close()
	check(not JsonFile.read(path, false).ok, "with the backup not allowed, a damaged file fails closed")
	var recovered := JsonFile.read(path)
	check(recovered.ok and recovered.recovered and recovered.data == {"v": "1"}, "a damaged file falls back to the backup")
	check(JsonFile.write(path, {"v": "4"}), "saving after damage works")
	check(JsonFile.read(path + ".bak").data == {"v": "1"}, "a damaged file is never copied over the good backup")

	var wrong := FileAccess.open(path, FileAccess.WRITE)
	wrong.store_string("[1, 2]")
	wrong.close()
	check(JsonFile.read(path).recovered, "valid JSON that is not an object counts as damaged")

	var both := FileAccess.open(path + ".bak", FileAccess.WRITE)
	both.store_string("nope")
	both.close()
	check(not JsonFile.read(path).ok, "damage in both files is reported, not hidden")

	check(not JsonFile.write(folder.path_join("missing-folder").path_join("x.json"), {"v": "1"}), "a failed write reports failure")
	for suffix in ["", ".tmp", ".bak"]:
		DirAccess.remove_absolute(path + suffix)
	print("JSON file helper: %d failures" % failures)
	quit(1 if failures > 0 else 0)
