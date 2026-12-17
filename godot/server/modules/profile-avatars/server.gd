extends RefCounted
const IDS=["neutral-wanderer","male-wanderer","female-ranger","female-mage","female-guardian"]
var directory:=""
var choices:Dictionary={}
var storage
func initialize(data_directory:String,store=null) -> bool:
	storage=store
	if storage==null:
		storage=preload("res://module_document_store.gd").new()
		if not storage.configure("profile-avatars",data_directory): return false
	var loaded=storage.read_document("avatars",{})
	if not loaded.get("ok",false): return false
	choices=loaded.data
	for id in choices.values():
		if id not in IDS: return false
	return true
func handle(method:String,path:String,body:Dictionary,context:Dictionary) -> Dictionary:
	var viewer=str(context.viewer)
	if path.get_slice("?",0)=="/v1/avatars/profile" and method=="GET":
		var target=path.get_slice("username=",1).get_slice("&",0).uri_decode()
		if target.is_empty(): target=viewer
		return {"code":200,"body":{"ok":true,"avatar":{"username":target,"id":choices.get(target,"neutral-wanderer")}}}
	if path=="/v1/avatars/select" and method=="POST":
		var id=str(body.get("avatar_id",""))
		if id not in IDS: return {"code":400,"body":{"ok":false,"error":"Choose a valid free portrait."}}
		var before=choices.duplicate(true); choices[viewer]=id
		if not _save(): choices=before; return {"code":503,"body":{"ok":false,"error":"Could not save account portrait."}}
		return {"code":200,"body":{"ok":true,"avatar":{"username":viewer,"id":id}}}
	return {"code":404,"body":{"ok":false,"error":"Portrait route not found."}}
func _save() -> bool:
	return storage.write_document("avatars",choices)
