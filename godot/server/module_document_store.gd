extends RefCounted
## Core storage contract: optional modules own namespaced documents, never tables.
var module_namespace:=""
var directory:=""
var database
var revisions:Dictionary={}

func configure(owner:String,data_directory:String,repository=null) -> bool:
	var pattern=RegEx.new(); pattern.compile("^[a-z0-9][a-z0-9._-]{0,63}$")
	if pattern.search(owner)==null: return false
	module_namespace=owner; directory=data_directory.path_join("modules").path_join(owner); database=repository
	return database!=null or DirAccess.make_dir_recursive_absolute(directory)==OK

func read_document(key:String,default_data:Dictionary) -> Dictionary:
	if not key.is_valid_ascii_identifier(): return {"ok":false}
	if database!=null:
		var loaded:Dictionary=database.load_document(module_namespace,key)
		if not loaded.get("ok",false): return {"ok":false}
		revisions[key]=loaded.revision
		return {"ok":true,"data":loaded.data if loaded.exists else default_data.duplicate(true)}
	var path=directory.path_join(key+".json")
	if not FileAccess.file_exists(path): return {"ok":true,"data":default_data.duplicate(true)}
	var parser=JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path))!=OK or not parser.data is Dictionary: return {"ok":false}
	return {"ok":true,"data":parser.data}

func write_document(key:String,data:Dictionary) -> bool:
	if not key.is_valid_ascii_identifier(): return false
	if database!=null:
		var revision=int(revisions.get(key,0))
		if not database.save_document(module_namespace,key,data,revision): return false
		revisions[key]=revision+1; return true
	var path=directory.path_join(key+".json")
	var file=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file==null: return false
	file.store_string(JSON.stringify(data)); file.flush(); var ok=file.get_error()==OK; file.close()
	return ok and DirAccess.rename_absolute(path+".tmp",path)==OK

## Removes a document. True when it is gone afterwards, also when it never existed.
func delete_document(key:String) -> bool:
	if not key.is_valid_ascii_identifier(): return false
	if database!=null:
		if not database.delete_document(module_namespace,key): return false
		revisions.erase(key); return true
	var path=directory.path_join(key+".json")
	if not FileAccess.file_exists(path): return true
	return DirAccess.remove_absolute(path)==OK
