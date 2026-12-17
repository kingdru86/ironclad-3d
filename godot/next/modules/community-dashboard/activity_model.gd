extends RefCounted
signal changed
var entries:Array=[]
var images:Dictionary={}
var filter:="all"
var message:=""
var transport
var viewer:=""
var sharing:="friends"
var automatic_sharing:=false
var online:=false
var post_revision:=0

func configure(context:Dictionary):
	if viewer!=str(context.account.get("username","")):
		entries.clear(); images.clear(); message=""; online=false
	viewer=str(context.account.get("username",""))
	if transport!=context.get("transport"):
		disconnect_transport(); transport=context.get("transport")
		if transport!=null: transport.completed.connect(_response)
	refresh()

func disconnect_transport():
	if transport!=null and is_instance_valid(transport) and transport.completed.is_connected(_response): transport.completed.disconnect(_response)
	transport=null

func refresh():
	if transport==null or transport.session_token.is_empty():
		message="Sign in to see your community activity."; return
	transport.request_json("/v1/activity/feed?filter="+filter,{},true,HTTPClient.METHOD_GET)

func set_filter(value:String):
	if value not in ["all","friends","games","posts"]: return
	filter=value; refresh(); changed.emit()

func post(body:String,image_data:String=""):
	if transport==null or transport.session_token.is_empty(): message="Sign in to publish a post."; changed.emit(); return
	transport.request_json("/v1/activity/posts",{"body":body,"visibility":sharing,"image":image_data})

func react(id:String):
	if transport!=null: transport.request_json("/v1/activity/react",{"id":id})

func comment(id:String,body:String):
	if transport!=null: transport.request_json("/v1/activity/comment",{"id":id,"body":body})

func load_image(id:String):
	if transport!=null: transport.request_json("/v1/activity/image?id="+id,{},true,HTTPClient.METHOD_GET)

func preferences(visibility:String,automatic:bool):
	if transport!=null: transport.request_json("/v1/activity/preferences",{"visibility":visibility,"automatic":automatic})

func _response(result:Dictionary):
	if not str(result.get("path","")).begins_with("/v1/activity/"): return
	if not result.get("ok",false): message=str(result.get("message","Activity service unavailable.")); changed.emit(); return
	online=true; message=""
	if str(result.path)=="/v1/activity/posts": post_revision+=1
	if result.has("activities"): entries=result.activities
	if result.has("preferences"):
		sharing=str(result.preferences.get("visibility","friends")); automatic_sharing=bool(result.preferences.get("automatic",false))
	if result.has("image"):
		var image=Image.new()
		if image.load_png_from_buffer(Marshalls.base64_to_raw(result.image.data))==OK: images[str(result.image.id)]=ImageTexture.create_from_image(image)
	if not result.has("activities") and not result.has("image"): refresh()
	changed.emit()
