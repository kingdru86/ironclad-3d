extends RefCounted

## Single-writer persistent activity module. Accounts/identity remain core-owned.
const KINDS=["post","announcement","achievement","pvp","rare_item","pet","guild","progression"]
var directory:=""
var state:Dictionary={"version":1,"posts":[],"preferences":{}}
var ready:=false
var storage

func initialize(data_directory:String,store=null) -> bool:
	storage=store
	if storage==null:
		storage=preload("res://module_document_store.gd").new()
		if not storage.configure("activity-center",data_directory): return false
	var loaded=storage.read_document("feed",state)
	if not loaded.get("ok",false): return false
	state=loaded.data
	if state.get("version",0)!=1 or not state.get("posts") is Array or not state.get("preferences") is Dictionary: return false
	ready=true; return true

func handle(method:String,route:String,body:Dictionary,context:Dictionary) -> Dictionary:
	if not ready: return result(503,{"error":"Activity storage unavailable."})
	var path=route.get_slice("?",0)
	var viewer=str(context.viewer)
	var prefs:Dictionary=state.preferences.get(viewer,{"visibility":"friends","automatic":false})
	if path=="/v1/activity/feed" and method=="GET":
		var filter="all"
		if route.contains("filter="): filter=route.get_slice("filter=",1).get_slice("&",0)
		if filter not in ["all","friends","games","posts"]: return result(400,{"error":"Invalid activity filter."})
		var visible:Array=[]
		for item in state.posts:
			if not _can_view(item,context): continue
			if filter=="friends" and item.author not in context.friends: continue
			if filter=="games" and item.kind in ["post","announcement"]: continue
			if filter=="posts" and item.kind!="post": continue
			var public_item:Dictionary=item.duplicate(true); public_item.erase("image")
			visible.append(public_item)
		visible.sort_custom(func(a,b): return float(a.created_at)>float(b.created_at))
		return result(200,{"activities":visible.slice(0,50),"preferences":prefs})
	var before=state.duplicate(true)
	if path=="/v1/activity/preferences" and method=="POST":
		var visibility=str(body.get("visibility","friends"))
		if visibility not in ["friends","public"] or not body.get("automatic",false) is bool: return result(400,{"error":"Invalid sharing preferences."})
		state.preferences[viewer]={"visibility":visibility,"automatic":body.get("automatic",false)}
	elif path=="/v1/activity/posts" and method=="POST":
		var text=str(body.get("body","")).strip_edges(); var visibility=str(body.get("visibility","friends")); var image=str(body.get("image",""))
		if text.length()>4000 or (text.is_empty() and image.is_empty()) or visibility not in ["friends","public"]: return result(400,{"error":"Write a post up to 4,000 characters and choose Friends or Public."})
		if body.has("kind") and str(body.kind)!="post": return result(403,{"error":"Game accomplishments must come from a trusted server module."})
		if not image.is_empty() and not _valid_png(image): return result(400,{"error":"Use a PNG screenshot up to 512 KiB and 2048×2048 pixels."})
		state.posts.append({"id":Crypto.new().generate_random_bytes(16).hex_encode(),"author":viewer,"kind":"post","body":text,"title":"","visibility":visibility,"created_at":Time.get_unix_time_from_system(),"comments":[],"reactions":[],"has_image":not image.is_empty(),"image":image})
	elif path in ["/v1/activity/react","/v1/activity/comment"] and method=="POST":
		var item=_find(str(body.get("id","")))
		if item.is_empty() or not _can_view(item,context): return result(404,{"error":"Activity not found."})
		if path.ends_with("react"):
			if viewer in item.reactions: item.reactions.erase(viewer)
			else: item.reactions.append(viewer)
		else:
			var text=str(body.get("body","")).strip_edges()
			if text.is_empty() or text.length()>1000: return result(400,{"error":"Comment must contain 1–1,000 characters."})
			item.comments.append({"author":viewer,"body":text,"created_at":Time.get_unix_time_from_system()})
	elif path=="/v1/activity/image" and method=="GET":
		var item=_find(route.get_slice("id=",1).get_slice("&",0))
		if item.is_empty() or not _can_view(item,context) or not item.has_image: return result(404,{"error":"Screenshot unavailable."})
		return result(200,{"image":{"id":item.id,"data":item.image}})
	else: return result(404,{"error":"Activity route not found."})
	if not _save(): state=before; return result(503,{"error":"Could not persist activity. Try again."})
	return result(200,{"preferences":state.preferences.get(viewer,prefs)})

func record_activity(author:String,kind:String,text:String,title:String="",visibility:String="friends") -> bool:
	# This method is callable only by trusted installed server providers; no public
	# HTTP route accepts achievement kinds or an arbitrary author identity.
	if kind not in KINDS or kind=="post" or visibility not in ["friends","public"]: return false
	var prefs:Dictionary=state.preferences.get(author,{"automatic":false})
	if kind!="announcement" and not bool(prefs.get("automatic",false)): return false
	if kind!="announcement": visibility=str(prefs.get("visibility","friends"))
	var before=state.duplicate(true)
	state.posts.append({"id":Crypto.new().generate_random_bytes(16).hex_encode(),"author":author,"kind":kind,"body":text,"title":title,"visibility":visibility,"created_at":Time.get_unix_time_from_system(),"comments":[],"reactions":[],"has_image":false})
	if not _save(): state=before; return false
	return true

func _can_view(item:Dictionary,context:Dictionary) -> bool:
	if context.has("is_blocked") and item.author!=context.viewer and context.is_blocked.call(item.author): return false
	return item.visibility=="public" or item.author==context.viewer or item.author in context.friends

func _find(id:String) -> Dictionary:
	for item in state.posts:
		if item.id==id: return item
	return {}

func _valid_png(encoded:String) -> bool:
	if encoded.length()>700000: return false
	if encoded.length()%4!=0: return false
	var alphabet=RegEx.new(); alphabet.compile("^[A-Za-z0-9+/]*={0,2}$")
	if alphabet.search(encoded)==null: return false
	var bytes=Marshalls.base64_to_raw(encoded)
	if bytes.size()<24 or bytes.size()>524288 or bytes.slice(0,8)!=PackedByteArray([137,80,78,71,13,10,26,10]): return false
	var width=(int(bytes[16])<<24)|(int(bytes[17])<<16)|(int(bytes[18])<<8)|int(bytes[19])
	var height=(int(bytes[20])<<24)|(int(bytes[21])<<16)|(int(bytes[22])<<8)|int(bytes[23])
	if width<1 or height<1 or width>2048 or height>2048: return false
	var image=Image.new()
	return image.load_png_from_buffer(bytes)==OK

func _save() -> bool:
	return storage.write_document("feed",state)

func result(code:int,body:Dictionary) -> Dictionary:
	body["ok"]=code>=200 and code<300
	return {"code":code,"body":body}
