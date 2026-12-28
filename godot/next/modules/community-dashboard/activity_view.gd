extends VBoxContainer
## The community activity feed: a post box and the list of recent posts.
var context:Dictionary
var model
var feed:VBoxContainer
var feedback:Label
var draft:TextEdit
var attachment:=""
var seen_post_revision:=0
## The app's game style when the dashboard runs in the iron look, else null (theme colours).
var iron
var share_toggle:CheckBox
var share_kinds:HFlowContainer
## Each kind's card: its label and accent colour (the edge and the label).
const KIND_STYLE:={"post":["",Color("#5b5345")],"share":["SHARED",Color("#8c7a5a")],"announcement":["OFFICIAL",Color("#e6c27a")],
	"achievement":["ACHIEVEMENT",Color("#e6c27a")],"progression":["LEVEL",Color("#7fb3ff")],"guild":["GUILD",Color("#5fbf6a")],
	"rare_item":["RARE FIND",Color("#da7cff")],"pvp":["PVP",Color("#ff5358")],"boss":["BOSS",Color("#ff8a3d")],
	"pet":["BATTLE PET",Color("#66d9c4")],"territory":["TERRITORY",Color("#c9a35a")],"event":["EVENT",Color("#9fa8ff")]}
## Visibility choices in the order the menu shows them.
const VISIBILITIES:=["friends","public","private"]
## Milestone kinds a player can share automatically, with their menu names.
const SHARE_KINDS:=[["progression","Levels"],["achievement","Achievements"],["guild","Guilds"],["rare_item","Rare finds"],["pvp","PvP"],["boss","Bosses"],["pet","Battle Pets"],["territory","Territory"],["event","Events"]]

func _ready():
	name="ActivityCenter"
	add_theme_constant_override("separation",12)
	iron=context.get("style")
	var title=label("ACTIVITY",23,"highlight")
	title.name="ActivityTitle"
	if iron!=null: title.add_theme_font_override("font",iron.title_font(4)); iron.label(title,"title",4)
	add_child(title)
	var filters=HBoxContainer.new()
	filters.name="ActivityFilters"
	filters.add_theme_constant_override("separation",4)
	add_child(filters)
	for item in ["All","Friends","Games","Posts"]:
		var button=Button.new()
		button.text=item
		button.toggle_mode=true
		button.button_pressed=model.filter==item.to_lower()
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y=36
		button.add_theme_stylebox_override("normal",style("panel"))
		button.add_theme_stylebox_override("pressed",style("selected_navigation"))
		button.add_theme_color_override("font_color",token("text"))
		if iron!=null: iron.tab(button,button.button_pressed)
		button.pressed.connect(func(): model.set_filter(item.to_lower())); filters.add_child(button)
	var composer=PanelContainer.new()
	composer.name="PostComposer"
	composer.add_theme_stylebox_override("panel",style("card"))
	add_child(composer)
	var box=VBoxContainer.new()
	composer.add_child(box)
	draft=TextEdit.new()
	draft.placeholder_text="What's on your mind?"
	draft.custom_minimum_size.y=74
	draft.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	draft.add_theme_color_override("font_color",token("text"))
	draft.add_theme_stylebox_override("normal",style("card"))
	if iron!=null: iron.field_box(draft)
	box.add_child(draft)
	var actions=HBoxContainer.new()
	box.add_child(actions)
	var media=Button.new()
	media.text="▧"
	media.tooltip_text="Attach PNG screenshot (up to 512 KiB)"
	media.pressed.connect(_choose_image)
	actions.add_child(media)
	var smile=Button.new(); smile.text="☺"; smile.tooltip_text="Insert a smile"; smile.pressed.connect(func(): draft.insert_text_at_caret(" ☺")); actions.add_child(smile)
	var privacy=OptionButton.new()
	privacy.name="PostPrivacy"
	for choice in ["Friends","Public","Only me"]: privacy.add_item(choice)
	privacy.selected=maxi(VISIBILITIES.find(model.sharing),0); privacy.item_selected.connect(func(index): model.sharing=VISIBILITIES[index]); privacy.size_flags_horizontal=Control.SIZE_EXPAND_FILL; actions.add_child(privacy)
	var post=Button.new()
	post.text="POST"
	post.custom_minimum_size=Vector2(120,40)
	if iron!=null: iron.button(post)
	else: var primary=style("card"); primary.bg_color=context.appearance.accent(); post.add_theme_stylebox_override("normal",primary); post.add_theme_color_override("font_color",context.appearance.token("on_accent"))
	post.pressed.connect(func(): model.post(draft.text,attachment)); actions.add_child(post)
	for small in [media,smile]:
		if iron!=null: iron.button(small,true)
	if iron!=null: iron.button(privacy,true)
	# Game milestones (levels, rebirths, guilds) only reach the feed for players who share them.
	share_toggle=CheckBox.new()
	share_toggle.name="ShareMilestones"
	share_toggle.text="Share my game milestones"
	share_toggle.add_theme_color_override("font_color",token("muted"))
	share_toggle.add_theme_color_override("font_pressed_color",token("text"))
	share_toggle.add_theme_color_override("font_hover_color",token("text"))
	share_toggle.toggled.connect(func(on:bool): model.automatic_sharing=on; model.preferences(model.sharing,on); _sync_sharing()); box.add_child(share_toggle)
	# Which kinds of milestone are shared, one by one (shown while sharing is on).
	share_kinds=HFlowContainer.new()
	share_kinds.name="ShareKinds"
	share_kinds.add_theme_constant_override("h_separation",10)
	box.add_child(share_kinds)
	for pair in SHARE_KINDS:
		var toggle=CheckBox.new()
		toggle.name="Share_"+pair[0]
		toggle.text=pair[1]
		toggle.add_theme_font_size_override("font_size",12)
		toggle.add_theme_color_override("font_color",token("muted"))
		var kind:String=pair[0]
		toggle.toggled.connect(func(on:bool): model.shared_kinds[kind]=on; model.preferences(model.sharing,true,{kind:on})); share_kinds.add_child(toggle)
	_sync_sharing()
	if model.staff: box.add_child(_announcer())
	feedback=label("",12,"muted")
	add_child(feedback)
	feed=VBoxContainer.new()
	feed.add_theme_constant_override("separation",12)
	add_child(feed)
	model.changed.connect(_render_feed)
	seen_post_revision=model.post_revision
	var refresh=Timer.new()
	refresh.wait_time=15
	refresh.timeout.connect(model.refresh)
	add_child(refresh)
	refresh.start()
	_render_feed()

## Shows the saved sharing choices (they arrive with the feed) without sending them back.
func _sync_sharing():
	if not is_instance_valid(share_toggle): return
	share_toggle.set_pressed_no_signal(model.automatic_sharing)
	share_kinds.visible=model.automatic_sharing
	for toggle in share_kinds.get_children(): toggle.set_pressed_no_signal(bool(model.shared_kinds.get(str(toggle.name).trim_prefix("Share_"),true)))

func _exit_tree():
	if model!=null and model.changed.is_connected(_render_feed): model.changed.disconnect(_render_feed)

func _render_feed():
	if not is_instance_valid(feed): return
	if model.post_revision!=seen_post_revision:
		seen_post_revision=model.post_revision
		draft.clear()
		attachment=""
	for child in feed.get_children(): child.queue_free()
	feedback.text=model.message
	_sync_sharing()
	if model.entries.is_empty() and model.filter!="all":
		feed.add_child(label("Nothing here yet",18,"highlight"))
		feed.add_child(label("Nothing matches this filter.",13,"muted"))
		return
	if model.entries.is_empty():
		feed.add_child(label("Nothing here yet",18,"highlight"))
		feed.add_child(label("Posts from you and your friends show up here, newest first, along with the game milestones you choose to share.",13,"muted"))
		return
	for entry in model.entries:
		feed.add_child(_render_entry(entry))


## One post: header with its actions, the words (or the editor), screenshot, reactions and comments.
func _render_entry(entry:Dictionary) -> PanelContainer:
	var id:=str(entry.get("id",""))
	var mine:bool=str(entry.get("author",""))==model.viewer
	var kind:=str(entry.get("kind","post"))
	var look:Array=KIND_STYLE.get(kind,KIND_STYLE["post"])
	var card=PanelContainer.new()
	card.name="ActivityCard"
	card.set_meta("kind",kind)
	card.add_theme_stylebox_override("panel",_card_style(Color("#e6c27a") if entry.get("pinned",false) else look[1]))
	var box=VBoxContainer.new()
	box.add_theme_constant_override("separation",8)
	card.add_child(box)
	var top=HBoxContainer.new()
	top.add_theme_constant_override("separation",8)
	box.add_child(top)
	var author:=str(entry.get("author",""))
	top.add_child(_portrait(author))
	var identity=VBoxContainer.new()
	identity.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	identity.add_theme_constant_override("separation",0)
	top.add_child(identity)
	var name_row=HBoxContainer.new()
	name_row.add_theme_constant_override("separation",8)
	identity.add_child(name_row)
	var who=_link(author,16,func(): _open_profile(author)); who.name="AuthorLink"; name_row.add_child(who)
	if not str(look[0]).is_empty():
		var tag=label(str(look[0]),11)
		tag.name="KindTag"
		tag.autowrap_mode=TextServer.AUTOWRAP_OFF
		tag.add_theme_color_override("font_color",look[1])
		tag.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		name_row.add_child(tag)
	if entry.get("pinned",false):
		var pinned=label("PINNED",11,"highlight")
		pinned.name="PinnedTag"
		pinned.autowrap_mode=TextServer.AUTOWRAP_OFF
		pinned.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		name_row.add_child(pinned)
	var age:=_age(int(entry.get("created_at",0)))
	if entry.has("edited_at"): age+="  •  edited"
	if str(entry.get("visibility",""))=="private": age+="  •  only you"
	identity.add_child(label(age,12,"muted"))
	top.add_child(_kind_icon(kind))
	if entry.get("kind","post")=="post":
		if mine:
			top.add_child(small_button("EDIT",func(): model.start_editing(id)))
			top.add_child(small_button("DELETE",func(): model.delete_post(id)))
		else:
			top.add_child(small_button("REPORT",func(): model.report(id)))
	if not str(entry.get("title","")).is_empty(): box.add_child(label(str(entry.title),17,"highlight"))
	if model.editing_id==id:
		box.add_child(_editor(id,str(entry.get("body",""))))
	elif not str(entry.get("body","")).is_empty():
		box.add_child(label(str(entry.get("body","")),15))
	if entry.get("item") is Dictionary: box.add_child(_item_row(entry.item))
	if not str(entry.get("guild","")).is_empty():
		var guild=_link("⚑ "+str(entry.guild),13,func(): _open_profile(author)); guild.name="GuildLink"; guild.tooltip_text="Guild of "+author; box.add_child(guild)
	if not str(entry.get("opponent","")).is_empty():
		box.add_child(label("vs %s%s" % [str(entry.opponent),("  —  "+str(entry.get("result",""))) if not str(entry.get("result","")).is_empty() else ""],14,"text"))
	if entry.get("shared") is Dictionary: box.add_child(_shared_box(entry.shared))
	if entry.get("has_image",false): box.add_child(_screenshot(id))
	var controls=HBoxContainer.new()
	box.add_child(controls)
	var reaction=Button.new(); reaction.text="♡ "+str(entry.get("reactions",[]).size()); reaction.tooltip_text="Toggle reaction"; reaction.pressed.connect(func(): model.react(id)); controls.add_child(reaction)
	var comment=LineEdit.new()
	comment.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	controls.add_child(comment)
	if iron!=null: iron.button(reaction,true); iron.field(comment)
	comment.text=str(model.comment_drafts.get(id,"")); comment.text_changed.connect(func(value:String): model.comment_drafts[id]=value)
	var replying:bool=model.reply_post==id
	comment.placeholder_text="Reply to %s…" % model.reply_name if replying else "Write a comment…"
	var send=Button.new(); send.text="↵"; send.tooltip_text="Post comment"; send.pressed.connect(func(): model.comment(id,comment.text,model.reply_to if replying else "")); controls.add_child(send)
	if iron!=null: iron.button(send,true)
	if replying: controls.add_child(small_button("CANCEL",func(): model.stop_replying(); model.changed.emit()))
	if kind!="share" and str(entry.get("visibility",""))!="private":
		var share_button=small_button("SHARE",func(): model.share(id)); share_button.name="ShareButton"; controls.add_child(share_button)
	if kind=="announcement" and model.staff:
		controls.add_child(small_button("UNPIN" if entry.get("pinned",false) else "PIN",func(): model.pin(id,not entry.get("pinned",false))))
	for item in entry.get("comments",[]): box.add_child(_render_comment(id,item,mine))
	return card


## A comment or reply. Replies are indented under their comment's author line.
func _render_comment(post_id:String,item:Dictionary,post_is_mine:bool) -> HBoxContainer:
	var row=HBoxContainer.new()
	if str(item.get("parent",""))!="":
		var indent=Control.new()
		indent.custom_minimum_size.x=22
		row.add_child(indent)
	var deleted:bool=item.get("deleted",false)
	var words:="(comment deleted)" if deleted else str(item.author)+": "+str(item.body)
	var text=label(words,12,"muted")
	text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(text)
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
	var actions=HBoxContainer.new()
	editor.add_child(actions)
	actions.add_child(small_button("SAVE",func(): model.edit(id,field.text)))
	actions.add_child(small_button("CANCEL",func(): model.start_editing("")))
	return editor


func _screenshot(id:String) -> Control:
	if model.images.has(id):
		var photo=TextureRect.new()
		photo.name="Screenshot"
		photo.texture=model.images[id]
		photo.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		photo.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		photo.custom_minimum_size.y=170
		photo.tooltip_text="Tap to enlarge"
		photo.mouse_filter=Control.MOUSE_FILTER_STOP
		photo.gui_input.connect(func(event): if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT: expand_media(model.images[id]))
		return photo
	var load_photo=Button.new(); load_photo.text="▧ View screenshot"; load_photo.pressed.connect(func(): model.load_image(id))
	return load_photo


## Shows a screenshot full size over everything; tapping anywhere closes it.
func expand_media(texture:Texture2D) -> void:
	var layer=CanvasLayer.new()
	layer.name="MediaPreview"
	layer.layer=97
	get_tree().root.add_child(layer)
	var shade=ColorRect.new()
	shade.color=Color(0,0,0,0.85)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(shade)
	var photo=TextureRect.new()
	photo.texture=texture
	photo.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	photo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	photo.offset_left=40
	photo.offset_top=40
	photo.offset_right=-40
	photo.offset_bottom=-40
	photo.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layer.add_child(photo)
	shade.gui_input.connect(func(event): if event is InputEventMouseButton and event.pressed: layer.queue_free())


## A shared post: the original's author (a link), its title and words in an inset box.
func _shared_box(shared:Dictionary) -> PanelContainer:
	var inset=PanelContainer.new()
	inset.name="SharedPost"
	inset.add_theme_stylebox_override("panel",_card_style(token("border")))
	var column=VBoxContainer.new()
	inset.add_child(column)
	if shared.get("removed",false):
		column.add_child(label("This post is no longer available.",13,"muted"))
		return inset
	var original:=str(shared.get("author",""))
	column.add_child(_link(original,14,func(): _open_profile(original)))
	if not str(shared.get("title","")).is_empty(): column.add_child(label(str(shared.title),15,"highlight"))
	if not str(shared.get("body","")).is_empty(): column.add_child(label(str(shared.body),14))
	return inset


## A found item: its artwork (from the items module, when there) and its name in rarity colour.
func _item_row(item:Dictionary) -> HBoxContainer:
	var row=HBoxContainer.new()
	row.name="ItemFound"
	row.add_theme_constant_override("separation",10)
	var art=context.get("ui_factory").call("items.icon",{"slot":str(item.get("slot","")),"kind":str(item.get("kind",""))}) if context.get("ui_factory") is Callable else null
	var color:=Color.from_string(str(item.get("color","")),token("text"))
	var frame=PanelContainer.new()
	frame.custom_minimum_size=Vector2(52,52)
	frame.add_theme_stylebox_override("panel",_card_style(color,4))
	row.add_child(frame)
	if art is Texture2D:
		var icon=TextureRect.new()
		icon.name="ItemArt"
		icon.texture=art
		icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		frame.add_child(icon)
	var name_label=label(str(item.get("name","")),16)
	name_label.add_theme_color_override("font_color",color)
	name_label.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	return row


## The author's portrait, framed; tapping it opens their profile.
func _portrait(username:String) -> Control:
	var frame=PanelContainer.new()
	frame.name="AuthorPortrait"
	frame.custom_minimum_size=Vector2(48,48)
	frame.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	frame.mouse_filter=Control.MOUSE_FILTER_STOP
	frame.add_theme_stylebox_override("panel",_card_style(token("border"),2))
	var avatar_context:Dictionary=context.duplicate(); avatar_context["avatar_username"]=username
	var avatar=context.get("ui_factory").call("profile.avatar",avatar_context) if context.get("ui_factory") is Callable else null
	if avatar is Control:
		avatar.mouse_filter=Control.MOUSE_FILTER_IGNORE
		frame.add_child(avatar)
	else:
		var letter=label(username.left(1).to_upper(),20,"highlight")
		letter.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		frame.add_child(letter)
	frame.gui_input.connect(func(event): if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT: _open_profile(username))
	return frame


func _open_profile(username:String) -> void:
	if context.get("open_profile") is Callable and not username.is_empty(): context.open_profile.call(username)


func _link(text:String,font_size:int,action:Callable) -> Button:
	var link=Button.new()
	link.text=text
	link.flat=true
	link.focus_mode=Control.FOCUS_NONE
	link.alignment=HORIZONTAL_ALIGNMENT_LEFT
	link.add_theme_font_size_override("font_size",font_size)
	link.add_theme_color_override("font_color",token("text"))
	link.add_theme_color_override("font_hover_color",token("highlight"))
	link.set_meta("style","keep")
	link.pressed.connect(action)
	return link


## A recessed card with a coloured edge (the kind's accent).
func _card_style(edge:Color,margin:int=12) -> StyleBox:
	var box:StyleBox=style("card").duplicate()
	if box is StyleBoxFlat:
		box.border_color=edge
		box.set_border_width_all(2)
		box.set_content_margin_all(margin)
	return box


## Staff only: a title, the composer's text as the announcement, PIN and ANNOUNCE.
func _announcer() -> HBoxContainer:
	var row=HBoxContainer.new()
	row.name="Announcer"
	row.add_theme_constant_override("separation",6)
	var title=LineEdit.new()
	title.placeholder_text="Announcement title (uses the text above)"
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title.max_length=200
	if iron!=null: iron.field(title)
	row.add_child(title)
	var pinned=CheckBox.new()
	pinned.text="Pin"
	row.add_child(pinned)
	var send=small_button("ANNOUNCE",func(): model.announce(title.text,draft.text,pinned.button_pressed)); row.add_child(send)
	return row


func _kind_icon(kind:String) -> TextureRect:
	var names:={"achievement":"trophy","pvp":"swords","rare_item":"collections","pet":"friends","guild":"friends","progression":"trophy","announcement":"notifications","post":"messages","share":"messages","boss":"swords","territory":"trophy","event":"events"}
	var icon=TextureRect.new()
	icon.texture=load("res://modules/community-dashboard/assets/"+names.get(kind,"trophy")+".svg")
	icon.modulate=token("highlight")
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size=Vector2(28,30)
	return icon


func small_button(text:String,action:Callable) -> Button:
	var button=Button.new()
	button.text=text
	button.add_theme_font_size_override("font_size",11)
	button.pressed.connect(action)
	if iron!=null: iron.button(button,true)
	button.set_meta("style","keep")
	return button


func _choose_image():
	var picker=FileDialog.new()
	picker.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	picker.access=FileDialog.ACCESS_FILESYSTEM
	picker.use_native_dialog=true
	picker.filters=PackedStringArray(["*.png ; PNG screenshots"])
	add_child(picker)
	picker.file_selected.connect(func(path):
		var file=FileAccess.open(path,FileAccess.READ)
		if file==null: feedback.text="Could not open the screenshot."; return
		if file.get_length()>524288: feedback.text="Choose a PNG smaller than 512 KiB."; return
		attachment=Marshalls.raw_to_base64(file.get_buffer(file.get_length()))
		feedback.text="Screenshot attached."
		picker.queue_free()
	)
	picker.popup_centered_ratio(0.7)

func label(text:String,font_size:int,kind:String="text") -> Label:
	var l=Label.new()
	l.text=text
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size",font_size)
	l.add_theme_color_override("font_color",token(kind))
	return l

## A colour by theme token name; in the iron look the tokens map onto the game palette.
func token(name:String) -> Color:
	if iron!=null:
		match name:
			"text": return iron.TEXT
			"muted": return iron.MUTED
			"highlight": return iron.TITLE
			"border": return iron.EDGE
			"on_accent": return iron.SHADOW
	return context.appearance.token(name)

func style(role:String) -> StyleBox:
	if iron!=null:
		# Cards are dark slots inside the window; filter tabs use the iron tab look.
		return iron.slot(iron.EDGE,true) if role=="card" else iron.box("button_small_pressed" if role=="selected_navigation" else "button_small")
	var s=StyleBoxFlat.new()
	s.bg_color=context.appearance.token(role)
	s.border_color=context.appearance.token("border")
	s.set_border_width_all(1)
	s.set_corner_radius_all(12)
	s.set_content_margin_all(12)
	return s

func _age(timestamp:int) -> String:
	var seconds=maxi(0,int(Time.get_unix_time_from_system())-timestamp)
	return "Just now" if seconds<60 else "%d minutes ago" % int(seconds/60) if seconds<3600 else "%d hours ago" % int(seconds/3600) if seconds<86400 else "%d days ago" % int(seconds/86400)
