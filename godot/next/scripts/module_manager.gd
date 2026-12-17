class_name ModuleManager
extends RefCounted

## Generic plug-and-play module loader. It owns discovery, validation,
## dependency ordering, lifecycle, configuration and migration discovery.

const EventBusType=preload("res://scripts/event_bus.gd")
const CORE_API_VERSION := 1
const MODULE_ID_PATTERN := "^[a-z0-9][a-z0-9._-]*$"

signal module_changed(id:String, state:String)
signal module_error(id:String, reason:String)

var modules:Dictionary = {}
var ui_factories:Dictionary={}
var event_bus

func _init(bus = null):
	event_bus = bus if bus != null else EventBusType.new()

func register_manifest(manifest:Dictionary, provider:Object = null, source_path:String = "") -> bool:
	var validation=_validate_manifest(manifest)
	if not validation.ok:
		module_error.emit(str(manifest.get("id","")),validation.reason)
		return false
	var id=str(manifest.id)
	if modules.has(id):
		module_error.emit(id,"duplicate_id")
		return false
	var normalized=manifest.duplicate(true)
	normalized["dependencies"]=_string_array(normalized.get("dependencies",[]))
	normalized["capabilities"]=_string_array(normalized.get("capabilities",[]))
	modules[id]={"manifest":normalized,"provider":provider,"source_path":source_path,"config":{},"state":"registered","error":""}
	return true

func discover_manifest(path:String, provider:Object = null) -> bool:
	if not FileAccess.file_exists(path):
		module_error.emit(path,"manifest_not_found")
		return false
	var file=FileAccess.open(path,FileAccess.READ)
	if file == null:
		module_error.emit(path,"manifest_unreadable")
		return false
	var manifest=JSON.parse_string(file.get_as_text())
	if not manifest is Dictionary:
		module_error.emit(path,"manifest_invalid_json")
		return false
	return register_manifest(manifest,provider,path)

func discover_catalog(path:String, providers:Dictionary={}) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var file=FileAccess.open(path,FileAccess.READ)
	var catalog=JSON.parse_string(file.get_as_text()) if file != null else null
	if not catalog is Array:
		return 0
	var loaded=0
	for manifest_path in catalog:
		var manifest_file=str(manifest_path)
		var manifest_id=manifest_file.get_base_dir().get_file()
		if discover_manifest(manifest_file,providers.get(manifest_id,null)):
			loaded+=1
	return loaded

func initialize_catalog(path:String, providers:Dictionary={}) -> bool:
	var loaded=discover_catalog(path,providers)
	if loaded==0:
		return false
	for id in modules:
		if not load_config(str(id)):
			return false
		if not run_migrations(str(id)):
			return false
	return enable_all()

func enable(id:String) -> bool:
	return _enable(id,[])

func _enable(id:String, visiting:Array) -> bool:
	if not modules.has(id):
		return false
	var entry:Dictionary=modules[id]
	if entry.state=="enabled":
		return true
	if id in visiting:
		_set_error(id,"dependency_cycle")
		return false
	var next=visiting.duplicate(); next.append(id)
	for dependency in entry.manifest.dependencies:
		if not _enable(str(dependency),next):
			_set_error(id,"dependency_failed:%s" % dependency)
			return false
	var provider:Variant=entry.provider
	if provider==null and not str(entry.manifest.get("client_entrypoint","")).is_empty():
		var entry_script=get_entrypoint(id,"client")
		if entry_script==null: _set_error(id,"entrypoint_missing"); return false
		provider=entry_script.new(); entry.provider=provider
	if provider != null and provider.has_method("module_enable"):
		var result=provider.module_enable(self)
		if result is bool and not result:
			_set_error(id,"provider_enable_failed")
			return false
	entry.state="enabled"; entry.error=""
	module_changed.emit(id,entry.state)
	event_bus.publish("module.enabled",{"id":id,"version":entry.manifest.version})
	return true

func disable(id:String) -> bool:
	if not modules.has(id):
		return false
	for other_id in modules:
		var other:Dictionary=modules[other_id]
		if other.state=="enabled" and id in other.manifest.dependencies:
			_set_error(id,"required_by:%s" % other_id)
			return false
	var entry:Dictionary=modules[id]
	if entry.state!="enabled":
		entry.state="disabled"; entry.error=""; module_changed.emit(id,entry.state); return true
	var provider:Variant=entry.provider
	if provider != null and provider.has_method("module_disable"):
		var result=provider.module_disable(self)
		if result is bool and not result:
			_set_error(id,"provider_disable_failed")
			return false
	entry.state="disabled"; entry.error=""
	for slot in ui_factories.keys():
		if ui_factories[slot].owner==id: ui_factories.erase(slot)
	module_changed.emit(id,entry.state)
	event_bus.publish("module.disabled",{"id":id})
	return true

func register_ui(owner:String, slot:String, factory:Callable) -> bool:
	if not modules.has(owner) or ui_factories.has(slot) or not factory.is_valid(): return false
	ui_factories[slot]={"owner":owner,"factory":factory}
	return true

func build_ui(slot:String, context:Dictionary):
	if not ui_factories.has(slot): return null
	var item:Dictionary=ui_factories[slot]
	if get_state(item.owner)!="enabled": return null
	return item.factory.call(context)

func enable_all() -> bool:
	var order=_dependency_order()
	if order.is_empty() and not modules.is_empty():
		return false
	for id in order:
		if not enable(id):
			return false
	return true

func get_state(id:String) -> String:
	return str(modules.get(id,{}).get("state","missing"))

func get_error(id:String) -> String:
	return str(modules.get(id,{}).get("error",""))

func list_modules() -> Array:
	var result:Array=[]
	for id in modules:
		var entry:Dictionary=modules[id]
		result.append({"id":id,"version":entry.manifest.version,"state":entry.state,"error":entry.error,"dependencies":entry.manifest.dependencies,"capabilities":entry.manifest.capabilities})
	return result

func get_manifest(id:String) -> Dictionary:
	return modules.get(id,{}).get("manifest",{}).duplicate(true)

func get_entrypoint(id:String, side:String="client") -> Script:
	if not modules.has(id) or side not in ["client","server"]:
		return null
	var path=str(modules[id].manifest.get("%s_entrypoint" % side,""))
	if path.is_empty():
		return null
	if not ResourceLoader.exists(path):
		_set_error(id,"entrypoint_not_found:%s" % side)
		return null
	var script=load(path)
	return script if script is Script else null

func set_config(id:String, values:Dictionary) -> bool:
	if not modules.has(id): return false
	modules[id].config=values.duplicate(true)
	return true

func get_config(id:String) -> Dictionary:
	return modules.get(id,{}).get("config",{}).duplicate(true)

func load_config(id:String) -> bool:
	if not modules.has(id): return false
	var entry:Dictionary=modules[id]
	var path=str(entry.manifest.get("config_path",""))
	if path.is_empty() and not str(entry.source_path).is_empty(): path=str(entry.source_path).get_base_dir()+"/config.json"
	if path.is_empty() or not FileAccess.file_exists(path): return true
	var file=FileAccess.open(path,FileAccess.READ)
	var value=JSON.parse_string(file.get_as_text()) if file != null else null
	if not value is Dictionary:
		_set_error(id,"config_invalid"); return false
	entry.config=value.duplicate(true)
	return true

func migration_files(id:String) -> Array:
	if not modules.has(id): return []
	var entry:Dictionary=modules[id]
	var path=str(entry.manifest.get("migration_path",""))
	if path.is_empty() and not str(entry.source_path).is_empty(): path=str(entry.source_path).get_base_dir()+"/migrations"
	if path.is_empty() or not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)): return []
	var dir=DirAccess.open(path); var files:Array=[]
	if dir != null:
		for file_name in dir.get_files():
			if file_name.ends_with(".sql"): files.append(path+"/"+file_name)
	files.sort(); return files

func run_migrations(id:String, applied:Array=[]) -> bool:
	if not modules.has(id): return false
	var pending:Array=[]
	for path in migration_files(id):
		if path not in applied: pending.append(path)
	var provider:Variant=modules[id].provider
	if provider != null and provider.has_method("module_migrate"):
		var result=provider.module_migrate(self,pending)
		if result is bool and not result:
			_set_error(id,"migration_failed"); return false
	event_bus.publish("module.migrations_ready",{"id":id,"files":pending})
	return true

func _dependency_order() -> Array:
	var ordered:Array=[]; var visiting:Array=[]; var visited:Dictionary={}
	for id in modules:
		if not _visit(str(id),visiting,visited,ordered): return []
	return ordered

func _visit(id:String, visiting:Array, visited:Dictionary, ordered:Array) -> bool:
	if visited.has(id): return true
	if id in visiting or not modules.has(id):
		_set_error(id,"dependency_cycle" if id in visiting else "missing_dependency"); return false
	visiting.append(id)
	for dependency in modules[id].manifest.dependencies:
		if not _visit(str(dependency),visiting,visited,ordered): return false
	visiting.erase(id); visited[id]=true; ordered.append(id); return true

func _set_error(id:String, reason:String):
	if modules.has(id):
		modules[id].state="blocked" if reason.begins_with("dependency") or reason=="missing_dependency" else "failed"
		modules[id].error=reason
	module_error.emit(id,reason); module_changed.emit(id,get_state(id))

func _validate_manifest(manifest:Dictionary) -> Dictionary:
	var id=str(manifest.get("id","")).strip_edges(); var version=str(manifest.get("version","")).strip_edges()
	var regex=RegEx.new(); regex.compile(MODULE_ID_PATTERN)
	if id.is_empty() or regex.search(id)==null: return {"ok":false,"reason":"invalid_id"}
	if not _valid_version(version): return {"ok":false,"reason":"invalid_version"}
	var min_api=int(manifest.get("core_api_min",1)); var max_api=int(manifest.get("core_api_max",CORE_API_VERSION))
	if min_api<1 or max_api<min_api or CORE_API_VERSION<min_api or CORE_API_VERSION>max_api: return {"ok":false,"reason":"incompatible_core_api"}
	for key in ["dependencies","capabilities"]:
		if manifest.has(key) and not (manifest[key] is Array): return {"ok":false,"reason":"invalid_%s" % key}
	return {"ok":true}

func _valid_version(value:String) -> bool:
	var parts=value.split(".")
	if parts.size()!=3: return false
	for part in parts:
		if not part.is_valid_int() or int(part)<0: return false
	return true

func _string_array(value:Variant) -> Array:
	var result:Array=[]
	for item in value if value is Array else []:
		var text=str(item).strip_edges()
		if not text.is_empty() and text not in result: result.append(text)
	return result
