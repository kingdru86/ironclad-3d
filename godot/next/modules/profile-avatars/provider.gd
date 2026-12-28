extends RefCounted
## Profile avatars (client): the avatar catalog, each player's choice, and the view and picker.
signal changed
const Avatar=preload("view.gd")
const Picker=preload("picker.gd")
var catalog:Array=[]
var choices:Dictionary={}
var transport
var viewer:=""
var message:=""
var pending_users:Dictionary={}

func _init(): catalog=JSON.parse_string(FileAccess.get_file_as_string("res://modules/profile-avatars/catalog.json"))

func module_enable(manager) -> bool:
	return manager.register_ui("profile-avatars","profile.avatar",build_avatar) and manager.register_ui("profile-avatars","profile.avatar-picker",build_picker)

func module_disable(_manager) -> bool:
	if transport!=null and is_instance_valid(transport) and transport.completed.is_connected(_response): transport.completed.disconnect(_response)
	transport=null
	return true

func configure(context:Dictionary):
	viewer=str(context.account.get("username",""))
	if transport!=context.get("transport"):
		module_disable(null)
		transport=context.get("transport")
		if transport!=null: transport.completed.connect(_response)

func build_avatar(context:Dictionary):
	configure(context)
	var target=str(context.get("avatar_username",viewer))
	if transport!=null and not transport.session_token.is_empty() and not choices.has(target) and not pending_users.has(target):
		pending_users[target]=true
		transport.request_json("/v1/avatars/profile?username="+target.uri_encode(),{},true,HTTPClient.METHOD_GET)
	var image=Avatar.new()
	image.provider=self
	image.username=target
	return image

func build_picker(context:Dictionary):
	configure(context)
	var picker=Picker.new()
	picker.provider=self
	picker.compact=bool(context.get("compact",false))
	return picker

func texture(username:String):
	var id=str(choices.get(username,"neutral-wanderer"))
	var path="res://modules/profile-avatars/assets/"+id+".png"
	return load(path) if ResourceLoader.exists(path) else null

func select_avatar(id:String):
	if transport==null or transport.session_token.is_empty(): message="Sign in to save your account portrait."; changed.emit(); return
	transport.request_json("/v1/avatars/select",{"avatar_id":id})

func _response(result:Dictionary):
	if not str(result.get("path","")).begins_with("/v1/avatars/"): return
	if not result.get("ok",false): message=str(result.get("message","Could not load portrait.")); changed.emit(); return
	if result.has("avatar"):
		pending_users.erase(str(result.avatar.username))
		choices[str(result.avatar.username)]=str(result.avatar.id)
		message="Portrait saved." if str(result.path)=="/v1/avatars/select" else ""
	changed.emit()
