extends VBoxContainer
var context:Dictionary
var model
var feed:VBoxContainer
var feedback:Label
var draft:TextEdit
var attachment:=""
var seen_post_revision:=0

func _ready():
	name="ActivityCenter"; add_theme_constant_override("separation",12)
	var title=label("ϟ Activity Center",23); title.add_theme_color_override("font_color",context.appearance.token("text")); add_child(title)
	var filters=HBoxContainer.new(); filters.name="ActivityFilters"; filters.add_theme_constant_override("separation",4); add_child(filters)
	for item in ["All","Friends","Games","Posts"]:
		var button=Button.new(); button.text=item; button.toggle_mode=true; button.button_pressed=model.filter==item.to_lower(); button.size_flags_horizontal=Control.SIZE_EXPAND_FILL; button.custom_minimum_size.y=36; button.add_theme_stylebox_override("normal",style("panel")); button.add_theme_stylebox_override("pressed",style("selected_navigation")); button.add_theme_color_override("font_color",context.appearance.token("text")); button.pressed.connect(func(): model.set_filter(item.to_lower())); filters.add_child(button)
	var composer=PanelContainer.new(); composer.name="PostComposer"; composer.add_theme_stylebox_override("panel",style("card")); add_child(composer)
	var box=VBoxContainer.new(); composer.add_child(box)
	draft=TextEdit.new(); draft.placeholder_text="What's on your mind?"; draft.custom_minimum_size.y=74; draft.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY; draft.add_theme_color_override("font_color",context.appearance.token("text")); draft.add_theme_stylebox_override("normal",style("card")); box.add_child(draft)
	var actions=HBoxContainer.new(); box.add_child(actions)
	var media=Button.new(); media.text="▧"; media.tooltip_text="Attach PNG screenshot (up to 512 KiB)"; media.pressed.connect(_choose_image); actions.add_child(media)
	var smile=Button.new(); smile.text="☺"; smile.tooltip_text="Insert a smile"; smile.pressed.connect(func(): draft.insert_text_at_caret(" ☺")); actions.add_child(smile)
	var privacy=OptionButton.new(); privacy.add_item("Friends"); privacy.add_item("Public"); privacy.selected=1 if model.sharing=="public" else 0; privacy.item_selected.connect(func(index): model.sharing="public" if index==1 else "friends"); privacy.size_flags_horizontal=Control.SIZE_EXPAND_FILL; actions.add_child(privacy)
	var post=Button.new(); post.text="➤ Post"; post.custom_minimum_size=Vector2(75,38); var primary=style("card"); primary.bg_color=context.appearance.accent(); post.add_theme_stylebox_override("normal",primary); post.add_theme_color_override("font_color",context.appearance.token("on_accent")); post.pressed.connect(func(): model.post(draft.text,attachment)); actions.add_child(post)
	feedback=label("",12,"muted"); add_child(feedback)
	feed=VBoxContainer.new(); feed.add_theme_constant_override("separation",12); add_child(feed)
	model.changed.connect(_render_feed)
	seen_post_revision=model.post_revision
	var refresh=Timer.new(); refresh.wait_time=15; refresh.timeout.connect(model.refresh); add_child(refresh); refresh.start()
	_render_feed()

func _exit_tree():
	if model!=null and model.changed.is_connected(_render_feed): model.changed.disconnect(_render_feed)

func _render_feed():
	if not is_instance_valid(feed): return
	if model.post_revision!=seen_post_revision:
		seen_post_revision=model.post_revision; draft.clear(); attachment=""
	for child in feed.get_children(): child.queue_free()
	feedback.text=model.message
	if model.entries.is_empty():
		feed.add_child(label("Your activity starts here",18)); feed.add_child(label("Posts and shared game milestones appear chronologically. No recommendations or invented achievements.",13,"muted")); return
	for entry in model.entries:
		feed.add_child(_render_entry(entry))


## One post: header with its actions, the words (or the editor), screenshot, reactions and comments.
func _render_entry(entry:Dictionary) -> PanelContainer:
	var id:=str(entry.get("id",""))
	var mine:bool=str(entry.get("author",""))==model.viewer
	var card=PanelContainer.new(); card.name="ActivityCard"; card.add_theme_stylebox_override("panel",style("card"))
	var box=VBoxContainer.new(); box.add_theme_constant_override("separation",8); card.add_child(box)
	var top=HBoxContainer.new(); box.add_child(top)
	top.add_child(_kind_icon(str(entry.get("kind","post"))))
	var identity=VBoxContainer.new(); identity.size_flags_horizontal=Control.SIZE_EXPAND_FILL; top.add_child(identity)
	identity.add_child(label(str(entry.get("author","")),16))
	var age:=_age(int(entry.get("created_at",0)))
	if entry.has("edited_at"): age+="  •  edited"
	identity.add_child(label(age,12,"muted"))
	if entry.get("kind","post")=="post":
		if mine:
			top.add_child(small_button("EDIT",func(): model.start_editing(id)))
			top.add_child(small_button("DELETE",func(): model.delete_post(id)))
		else:
			top.add_child(small_button("REPORT",func(): model.report(id)))
	if model.editing_id==id:
		box.add_child(_editor(id,str(entry.get("body",""))))
	else:
		box.add_child(label(str(entry.get("body","")),15))
	if not str(entry.get("title","")).is_empty(): box.add_child(label(str(entry.title),16,"highlight"))
	if entry.get("has_image",false): box.add_child(_screenshot(id))
	var controls=HBoxContainer.new(); box.add_child(controls)
	var reaction=Button.new(); reaction.text="♡ "+str(entry.get("reactions",[]).size()); reaction.tooltip_text="Toggle reaction"; reaction.pressed.connect(func(): model.react(id)); controls.add_child(reaction)
	var comment=LineEdit.new(); comment.size_flags_horizontal=Control.SIZE_EXPAND_FILL; controls.add_child(comment)
	comment.text=str(model.comment_drafts.get(id,"")); comment.text_changed.connect(func(value:String): model.comment_drafts[id]=value)
	var replying:bool=model.reply_post==id
	comment.placeholder_text="Reply to %s…" % model.reply_name if replying else "Write a comment…"
	var send=Button.new(); send.text="↵"; send.tooltip_text="Post comment"; send.pressed.connect(func(): model.comment(id,comment.text,model.reply_to if replying else "")); controls.add_child(send)
	if replying: controls.add_child(small_button("CANCEL",func(): model.stop_replying(); model.changed.emit()))
	for item in entry.get("comments",[]): box.add_child(_render_comment(id,item,mine))
	return card


## A comment or reply. Replies are indented under their comment's author line.
func _render_comment(post_id:String,item:Dictionary,post_is_mine:bool) -> HBoxContainer:
	var row=HBoxContainer.new()
	if str(item.get("parent",""))!="":
		var indent=Control.new(); indent.custom_minimum_size.x=22; row.add_child(indent)
	var deleted:bool=item.get("deleted",false)
	var words:="(comment deleted)" if deleted else str(item.author)+": "+str(item.body)
	var text=label(words,12,"muted"); text.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(text)
	if deleted: return row
	var comment_id:=str(item.get("id",""))
	row.add_child(small_button("REPLY",func(): model.start_replying(post_id,comment_id,str(item.author))))
	if str(item.author)==model.viewer or post_is_mine:
		row.add_child(small_button("DELETE",func(): model.delete_comment(post_id,comment_id)))
	if str(item.author)!=model.viewer:
		row.add_child(small_button("REPORT",func(): model.report(post_id,comment_id)))
	return row


func _editor(id:String,current:String) -> VBoxContainer:
	var editor=VBoxContainer.new()
	var field=TextEdit.new(); field.text=model.edit_draft if model.edit_draft!="" else current; field.text_changed.connect(func(): model.edit_draft=field.text); field.custom_minimum_size.y=74; field.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY; editor.add_child(field)
	var actions=HBoxContainer.new(); editor.add_child(actions)
	actions.add_child(small_button("SAVE",func(): model.edit(id,field.text)))
	actions.add_child(small_button("CANCEL",func(): model.start_editing("")))
	return editor


func _screenshot(id:String) -> Control:
	if model.images.has(id):
		var photo=TextureRect.new(); photo.texture=model.images[id]; photo.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; photo.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED; photo.custom_minimum_size.y=170
		return photo
	var load_photo=Button.new(); load_photo.text="▧ View screenshot"; load_photo.pressed.connect(func(): model.load_image(id))
	return load_photo


func _kind_icon(kind:String) -> TextureRect:
	var names:={"achievement":"trophy","pvp":"swords","rare_item":"collections","pet":"friends","guild":"friends","progression":"trophy","announcement":"notifications","post":"messages"}
	var icon=TextureRect.new(); icon.texture=load("res://modules/community-dashboard/assets/"+names.get(kind,"trophy")+".svg"); icon.modulate=context.appearance.token("highlight"); icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED; icon.custom_minimum_size=Vector2(28,30)
	return icon


func small_button(text:String,action:Callable) -> Button:
	var button=Button.new(); button.text=text; button.add_theme_font_size_override("font_size",11); button.pressed.connect(action)
	return button


func _choose_image():
	var picker=FileDialog.new(); picker.file_mode=FileDialog.FILE_MODE_OPEN_FILE; picker.access=FileDialog.ACCESS_FILESYSTEM; picker.use_native_dialog=true; picker.filters=PackedStringArray(["*.png ; PNG screenshots"]); add_child(picker)
	picker.file_selected.connect(func(path):
		var file=FileAccess.open(path,FileAccess.READ)
		if file==null: feedback.text="Could not open the screenshot."; return
		if file.get_length()>524288: feedback.text="Choose a PNG smaller than 512 KiB."; return
		attachment=Marshalls.raw_to_base64(file.get_buffer(file.get_length())); feedback.text="Screenshot attached."; picker.queue_free()
	)
	picker.popup_centered_ratio(0.7)

func label(text:String,font_size:int,token:String="text") -> Label:
	var l=Label.new(); l.text=text; l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; l.add_theme_font_size_override("font_size",font_size); l.add_theme_color_override("font_color",context.appearance.token(token)); return l

func style(token:String) -> StyleBoxFlat:
	var s=StyleBoxFlat.new(); s.bg_color=context.appearance.token(token); s.border_color=context.appearance.token("border"); s.set_border_width_all(1); s.set_corner_radius_all(12); s.set_content_margin_all(12); return s

func _age(timestamp:int) -> String:
	var seconds=maxi(0,int(Time.get_unix_time_from_system())-timestamp)
	return "Just now" if seconds<60 else "%d minutes ago" % int(seconds/60) if seconds<3600 else "%d hours ago" % int(seconds/3600) if seconds<86400 else "%d days ago" % int(seconds/86400)
