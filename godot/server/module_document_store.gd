extends RefCounted
## Core storage contract: optional modules own namespaced documents, never tables.
const JsonFile=preload("res://json_file.gd")
var module_namespace:=""
var directory:=""
var database
var revisions:Dictionary={}

func configure(owner:String,data_directory:String,repository=null) -> bool:
	var pattern=RegEx.new()
	pattern.compile("^[a-z0-9][a-z0-9._-]{0,63}$")
	if pattern.search(owner)==null: return false
	module_namespace=owner
	directory=data_directory.path_join("modules").path_join(owner)
	database=repository
	return database!=null or DirAccess.make_dir_recursive_absolute(directory)==OK

func read_document(key:String,default_data:Dictionary) -> Dictionary:
	if not key.is_valid_ascii_identifier(): return {"ok":false}
	if database!=null:
		var loaded:Dictionary=database.load_document(module_namespace,key)
		if not loaded.get("ok",false): return {"ok":false}
		revisions[key]=loaded.revision
		return {"ok":true,"data":loaded.data if loaded.exists else default_data.duplicate(true)}
	var loaded:Dictionary=JsonFile.read(directory.path_join(key+".json"))
	if not loaded.ok: return {"ok":false}
	return {"ok":true,"data":loaded.data if loaded.exists else default_data.duplicate(true)}

func write_document(key:String,data:Dictionary) -> bool:
	if not key.is_valid_ascii_identifier(): return false
	if database!=null:
		var revision=int(revisions.get(key,0))
		if not database.save_document(module_namespace,key,data,revision): return false
		revisions[key]=revision+1
		return true
	return JsonFile.write(directory.path_join(key+".json"),data)
