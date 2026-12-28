extends RefCounted
## The community activity feed's data: posts, their images, the current filter and status message.
signal changed
var entries:Array=[]
var images:Dictionary={}
var filter:="all"
var message:=""
var transport
var viewer:=""
var sharing:="friends"
var automatic_sharing:=false
## Kind -> false for milestone kinds the player chose not to share automatically.
var shared_kinds:={}
## True for staff ("content.moderate"): they may post and pin official announcements.
var staff:=false
var online:=false
var post_revision:=0
var editing_id:=""  ## the post being edited, or ""
var reply_post:=""  ## the post a reply is being written under, or ""
var reply_to:=""  ## the comment being replied to
var reply_name:=""  ## who that comment's author is
var edit_draft:=""  ## text typed into the post editor, kept across redraws
var comment_drafts:={}  ## post id -> comment text typed but not yet sent

func configure(context:Dictionary):
	if viewer!=str(context.account.get("username","")):
		entries.clear()
		images.clear()
		message=""
		online=false
	viewer=str(context.account.get("username",""))
	staff="content.moderate" in context.account.get("permissions",[])
	if transport!=context.get("transport"):
		disconnect_transport()
		transport=context.get("transport")
		if transport!=null: transport.completed.connect(_response)
	refresh()

func disconnect_transport():
	if transport!=null and is_instance_valid(transport) and transport.completed.is_connected(_response): transport.completed.disconnect(_response)
	transport=null

func refresh():
	if transport==null or transport.session_token.is_empty():
		message="Sign in to see your community activity."
		return
	transport.request_json("/v1/activity/feed?filter="+filter,{},true,HTTPClient.METHOD_GET)

func set_filter(value:String):
	if value not in ["all","friends","games","posts"]: return
	filter=value
	refresh()
	changed.emit()

func post(body:String,image_data:String=""):
	if transport==null or transport.session_token.is_empty(): message="Sign in to publish a post."; changed.emit(); return
	transport.request_json("/v1/activity/posts",{"body":body,"visibility":sharing,"image":image_data})

func react(id:String):
	if transport!=null: transport.request_json("/v1/activity/react",{"id":id})

func comment(id:String,body:String,parent:String=""):
	if transport==null: return
	var data:={"id":id,"body":body}
	comment_drafts.erase(id)
	if parent!="": data["parent"]=parent
	transport.request_json("/v1/activity/comment",data)
	stop_replying()

## Post actions. Each reply refreshes the feed, so the screen always shows the server's truth.
func edit(id:String,body:String):
	if transport!=null: transport.request_json("/v1/activity/edit",{"id":id,"body":body})

func delete_post(id:String):
	if transport!=null: transport.request_json("/v1/activity/delete",{"id":id})

func delete_comment(id:String,comment_id:String):
	if transport!=null: transport.request_json("/v1/activity/comment/delete",{"id":id,"comment_id":comment_id})

func report(id:String,comment_id:String=""):
	if transport==null: return
	var data:={"id":id,"reason":"Reported from the feed"}
	if comment_id!="": data["comment_id"]=comment_id
	transport.request_json("/v1/activity/report",data)
	message="Reported. A moderator will look at it."
	changed.emit()

func start_editing(id:String):
	editing_id=id
	edit_draft=""
	changed.emit()

func start_replying(post_id:String,comment_id:String,name:String):
	reply_post=post_id
	reply_to=comment_id
	reply_name=name
	changed.emit()

func stop_replying():
	reply_post=""
	reply_to=""
	reply_name=""

func load_image(id:String):
	if transport!=null: transport.request_json("/v1/activity/image?id="+id,{},true,HTTPClient.METHOD_GET)

func preferences(visibility:String,automatic:bool,kinds:Dictionary={}):
	if transport==null: return
	var data:={"visibility":visibility,"automatic":automatic}
	if not kinds.is_empty(): data["kinds"]=kinds
	transport.request_json("/v1/activity/preferences",data)

## Shares a post to your own feed, seen by the people your current choice allows.
func share(id:String,body:String=""):
	if transport!=null: transport.request_json("/v1/activity/share",{"id":id,"body":body,"visibility":sharing})
	message="Shared to your feed."
	changed.emit()

## Staff: an official announcement, optionally pinned to the top of every feed.
func announce(title:String,body:String,pinned:bool):
	if transport!=null and staff: transport.request_json("/v1/activity/announce",{"title":title,"body":body,"pinned":pinned})

func pin(id:String,pinned:bool):
	if transport!=null and staff: transport.request_json("/v1/activity/pin",{"id":id,"pinned":pinned})

func _response(result:Dictionary):
	if not str(result.get("path","")).begins_with("/v1/activity/") or str(result.path).begins_with("/v1/activity/highlights"): return
	if not result.get("ok",false): message=str(result.get("message","Activity service unavailable.")); changed.emit(); return
	var message_changed:bool=message!="" or not online
	online=true
	message=""
	if str(result.path)=="/v1/activity/edit" or str(result.path)=="/v1/activity/delete": editing_id=""; edit_draft=""
	if str(result.path) in ["/v1/activity/posts","/v1/activity/announce"]: post_revision+=1
	if result.has("preferences"):
		sharing=str(result.preferences.get("visibility","friends"))
		automatic_sharing=bool(result.preferences.get("automatic",false))
		shared_kinds=result.preferences.get("kinds",{}) if result.preferences.get("kinds") is Dictionary else {}
	if result.get("activities") is Array:
		# The feed is polled; when nothing changed, do not redraw it under the player's fingers.
		var fresh:Array=result.activities.filter(func(item): return item is Dictionary)
		var unchanged:bool=entries==fresh
		entries=fresh
		if unchanged and not message_changed: return
	if result.has("image"):
		var image=Image.new()
		if image.load_png_from_buffer(Marshalls.base64_to_raw(result.image.data))==OK: images[str(result.image.id)]=ImageTexture.create_from_image(image)
	if not result.has("activities") and not result.has("image"): refresh()
	changed.emit()
