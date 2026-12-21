extends Control
var Regular=preload("fonts/DejaVuSans.ttf")
var Bold=preload("fonts/DejaVuSans-Bold.ttf")

var context:Dictionary
var center:=VBoxContainer.new()
var columns:HBoxContainer
var left:PanelContainer
var right:PanelContainer
var header:PanelContainer
## The theme's header artwork; null when the theme has none.
var header_art:Texture2D
var page:VBoxContainer
var appearance
var margins:MarginContainer
const BASE_MARGIN:=12

func _ready():
	name="CommunityShell"
	appearance=context.appearance
	Regular.multichannel_signed_distance_field=true; Bold.multichannel_signed_distance_field=true
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	var background=ColorRect.new(); background.color=appearance.token("background"); background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(background)
	margins=MarginContainer.new(); margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_margins()
	add_child(margins)
	page=VBoxContainer.new(); page.add_theme_constant_override("separation",8); margins.add_child(page)
	# clip_children masks the header's contents to its rounded panel shape.
	header=PanelContainer.new(); header.name="ThemeHeader"; header.clip_contents=true; header.clip_children=CanvasItem.CLIP_CHILDREN_AND_DRAW; var header_style=style("panel",18); header_style.set_content_margin_all(0); header.add_theme_stylebox_override("panel",header_style); page.add_child(header)
	var path=appearance.header_path()
	if ResourceLoader.exists(path):
		# The header is sized to the artwork's shape (see `_size_header`), so it fills it exactly.
		header_art=load(path)
		var art=TextureRect.new(); art.name="HeaderArtwork"; art.texture=header_art; art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED; art.size_flags_horizontal=Control.SIZE_EXPAND_FILL; art.size_flags_vertical=Control.SIZE_EXPAND_FILL; var rounded=ShaderMaterial.new(); rounded.shader=load("res://modules/community-dashboard/rounded_banner.gdshader"); art.material=rounded; header.add_child(art)
	# Header artwork fades in once when the page opens, so a theme or header change is a soft
	# transition rather than a hard swap. The tween only changes this panel's opacity.
	header.modulate.a=0.0
	create_tween().tween_property(header,"modulate:a",1.0,0.35)
	var bar=PanelContainer.new(); bar.add_theme_stylebox_override("panel",style("panel",12)); page.add_child(bar)
	var nav=HBoxContainer.new(); nav.add_theme_constant_override("separation",8); bar.add_child(nav)
	var brand=label(str(context.get("brand","IRONCLAD")),26); brand.size_flags_horizontal=Control.SIZE_EXPAND_FILL; nav.add_child(brand)
	for item in [["⌕","Search","SEARCH"],["☏","Messenger","MESSAGES"],["♧","Notifications","NOTIFICATIONS"],["⚙","Settings","SETTINGS"]]:
		var b=button("",item[2],false); b.icon=load("res://modules/community-dashboard/assets/"+item[2].to_lower()+".svg"); b.tooltip_text=item[1]; b.custom_minimum_size=Vector2(38,40); nav.add_child(b)
	var column_scroll=ScrollContainer.new(); column_scroll.name="ColumnViewport"; column_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; column_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL; page.add_child(column_scroll)
	columns=HBoxContainer.new(); columns.name="ThreeColumns"; columns.custom_minimum_size.x=540; columns.add_theme_constant_override("separation",8); columns.size_flags_horizontal=Control.SIZE_EXPAND_FILL; columns.size_flags_vertical=Control.SIZE_EXPAND_FILL; column_scroll.add_child(columns)
	left=rail(); left.name="ProfileRail"; columns.add_child(left)
	var left_scroll=ScrollContainer.new(); left_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; left.add_child(left_scroll)
	var menu=VBoxContainer.new(); menu.size_flags_horizontal=Control.SIZE_EXPAND_FILL; menu.add_theme_constant_override("separation",6); left_scroll.add_child(menu)
	var avatar=PanelContainer.new(); avatar.custom_minimum_size.y=92; avatar.add_theme_stylebox_override("panel",style("card",16)); menu.add_child(avatar)
	var portrait=context.ui_factory.call("profile.avatar",context)
	if portrait!=null:
		portrait.tooltip_text="Account portrait · change it in Profile"; avatar.add_child(portrait)
	else:
		var symbol=label(str(context.account.get("username","S")).left(1).to_upper(),36,"highlight"); symbol.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; avatar.add_child(symbol)
	var identity=label(str(context.account.get("username","Survivor")),19); identity.name="ProfileUsername"; menu.add_child(identity)
	var rank=label(str(context.account.get("rank","Player")),13,"muted"); menu.add_child(rank)
	var id_button=button(str(context.account.get("user_id","")),"PROFILE",false); id_button.add_theme_font_size_override("font_size",12); id_button.custom_minimum_size.y=26; menu.add_child(id_button)
	var own_presence=label("● Online",13,"highlight"); own_presence.add_theme_color_override("font_color",Color("#087D55") if appearance.resolved()=="light" else Color("#16D598")); menu.add_child(own_presence); menu.add_child(HSeparator.new())
	for item in [["⌂ Home","HOME"],["♙ Profile","PROFILE"],["♧ Friends","FRIENDS"],["☏ Messenger","MESSAGES"],["♧ Groups","GROUPS"],["◷ Events","EVENTS"],["▷ My Games","GAMES"],["◇ Collections","COLLECTIONS"],["⚙ Settings","SETTINGS"]]:
		var nav_button=button(item[0].substr(item[0].find(" ")+1),item[1],str(context.get("section","HOME"))==item[1]); nav_button.icon=load("res://modules/community-dashboard/assets/"+("friends" if item[1]=="GROUPS" else item[1].to_lower())+".svg"); nav_button.add_theme_constant_override("icon_max_width",18); menu.add_child(nav_button)
	menu.add_child(button("Log out","LOGOUT",false))
	var middle=PanelContainer.new(); middle.name="ActivityPanel"; middle.size_flags_horizontal=Control.SIZE_EXPAND_FILL; middle.add_theme_stylebox_override("panel",style("panel",14)); columns.add_child(middle)
	var scroll=ScrollContainer.new(); scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; middle.add_child(scroll)
	center.name="PageContent"; center.size_flags_horizontal=Control.SIZE_EXPAND_FILL; center.add_theme_constant_override("separation",10); scroll.add_child(center)
	right=rail(); right.name="FriendsRail"; columns.add_child(right)
	var right_scroll=ScrollContainer.new(); right_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; right.add_child(right_scroll)
	var social_box=VBoxContainer.new(); social_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL; social_box.add_theme_constant_override("separation",12); right_scroll.add_child(social_box)
	social_box.add_child(label("FRIENDS",15))
	if context.social.friends.is_empty(): social_box.add_child(label("Add friends to\nstart connecting.",12,"muted"))
	for friend in context.social.friends:
		var profile=context.social.get_profile(str(friend)); var state=context.social.get_presence(str(friend))
		var friend_row=HBoxContainer.new(); friend_row.add_theme_constant_override("separation",4); social_box.add_child(friend_row)
		var avatar_context=context.duplicate(); avatar_context.avatar_username=str(friend)
		var friend_avatar=context.ui_factory.call("profile.avatar",avatar_context)
		if friend_avatar!=null: friend_avatar.custom_minimum_size=Vector2(32,38); friend_row.add_child(friend_avatar)
		var user=button(str(friend),"FRIEND",false); user.size_flags_horizontal=Control.SIZE_EXPAND_FILL; user.pressed.connect(func(): context.open_profile.call(str(friend))); friend_row.add_child(user)
		var presence_label=label("● "+("In-game" if state.state=="in_game" else str(state.state).capitalize()),12,"muted" if state.state=="offline" else "highlight"); presence_label.tooltip_text=context.social.presence_text(str(friend)); social_box.add_child(presence_label)
		if state.state=="online": presence_label.add_theme_color_override("font_color",Color("#087D55") if appearance.resolved()=="light" else Color("#16D598"))
		elif state.state=="in_game": presence_label.add_theme_color_override("font_color",Color("#146FAD") if appearance.resolved()=="light" else Color("#55B5E9"))
	social_box.add_child(HSeparator.new()); social_box.add_child(label("MY GAMES",15))
	if context.social.my_games.is_empty(): social_box.add_child(label("No games added.",12,"muted"))
	else:
		for game in context.social.my_games:
			var tile=PanelContainer.new(); tile.custom_minimum_size.y=90; tile.add_theme_stylebox_override("panel",style("card",12)); social_box.add_child(tile)
			var cover=TextureRect.new(); var atlas=AtlasTexture.new(); var source=load(appearance.header_path()); atlas.atlas=source; atlas.region=Rect2(source.get_width()*0.6,0,source.get_width()*0.4,source.get_height()); cover.texture=atlas; cover.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; cover.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED; tile.add_child(cover)
			social_box.add_child(label(str(context.get("game_label","New World")),16))
			var play=button("▷ PLAY","GAMES",true); var play_style=style("button",10); play_style.bg_color=appearance.accent(); play.add_theme_stylebox_override("normal",play_style); play.add_theme_color_override("font_color",appearance.token("on_accent")); social_box.add_child(play)
	social_box.add_child(button("Browse games","GAMES",false))
	var footer=label("Community • "+appearance.definition().label+"   /   "+appearance.header_definition().label,11,"muted"); page.add_child(footer)
	get_viewport().size_changed.connect(_resize)
	_resize()
	context.content_ready.call(center)

## Scale of the header artwork relative to its own pixel size (0.5 = half size, so the
## 2172 x 724 zodiac banners show at 1086 x 362).
const HEADER_SCALE := 0.5
## Header size used when the theme has no artwork, in the banners' 3:1 shape.
const HEADER_FALLBACK_SIZE := Vector2(2172,724)

## Sizes the header banner: the whole artwork at HEADER_SCALE of its pixel size, centred,
## never cropped or stretched. On windows narrower than that, it shrinks evenly to the page
## width.
func _size_header():
	var art_size=Vector2(header_art.get_size()) if header_art!=null else HEADER_FALLBACK_SIZE
	var width=minf(art_size.x*HEADER_SCALE,maxf(size.x-24,1.0))
	header.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	header.custom_minimum_size=Vector2(width,width*art_size.y/art_size.x)

## The page edge margins: the usual 12, plus whatever the phone's camera cut-out, rounded
## corners or gesture bar take away (the display's "safe area"). Computers have no cut-out
## and keep 12. Insets are capped at a quarter of the screen so a wrong report cannot hide the page.
static func safe_margins(safe:Rect2i, screen:Vector2i, base:int) -> Dictionary:
	if screen.x<=0 or screen.y<=0 or safe.size.x<=0 or safe.size.y<=0:
		return {"left":base,"top":base,"right":base,"bottom":base}
	var cap_x:=screen.x/4
	var cap_y:=screen.y/4
	return {
		"left":base+clampi(safe.position.x,0,cap_x),
		"top":base+clampi(safe.position.y,0,cap_y),
		"right":base+clampi(screen.x-safe.end.x,0,cap_x),
		"bottom":base+clampi(screen.y-safe.end.y,0,cap_y),
	}

func _apply_margins():
	var sizes:=safe_margins(DisplayServer.get_display_safe_area(),DisplayServer.screen_get_size(),BASE_MARGIN)
	for edge in sizes: margins.add_theme_constant_override("margin_"+edge,sizes[edge])

func _resize():
	_apply_margins()
	var pixels=Vector2(get_window().size)
	var visible=get_viewport_rect().size
	var factor=visible.x/maxf(pixels.x,1)
	scale=Vector2(factor,factor); size=visible/factor
	var small=size.x<760
	left.custom_minimum_size.x=clampf(size.x*0.22,108,222)
	right.custom_minimum_size.x=clampf(size.x*0.22,112,224)
	_size_header()
	# Identical three-column structure at every size; only token sizes change.
	var theme=Theme.new(); theme.default_font=Regular; theme.default_font_size=14 if small else 16
	theme.set_color("font_color","Label",appearance.token("text"))
	theme.set_color("font_color","Button",appearance.token("text"))
	theme.set_color("font_color","LineEdit",appearance.token("text"))
	theme.set_stylebox("normal","LineEdit",style("card",8))
	for type in ["Button","OptionButton","CheckBox","LineEdit","TextEdit"]:
		theme.set_color("font_color",type,appearance.token("text")); theme.set_color("font_hover_color",type,appearance.token("text")); theme.set_color("font_pressed_color",type,appearance.token("text")); theme.set_color("font_disabled_color",type,appearance.token("muted")); theme.set_color("font_placeholder_color",type,appearance.token("muted")); theme.set_color("caret_color",type,appearance.token("text"))
		theme.set_stylebox("normal",type,style("card",8)); theme.set_stylebox("hover",type,style("button",8)); theme.set_stylebox("pressed",type,style("selected_navigation",8)); var focus=style("card",8); focus.bg_color=Color.TRANSPARENT; focus.border_color=appearance.token("highlight"); theme.set_stylebox("focus",type,focus)
	theme.set_stylebox("panel","PopupMenu",style("card",8)); theme.set_color("font_color","PopupMenu",appearance.token("text"))
	theme.set_stylebox("hover","PopupMenu",style("button",6)); theme.set_color("font_hover_color","PopupMenu",appearance.token("text"))
	self.theme=theme

func rail() -> PanelContainer:
	var p=PanelContainer.new(); p.add_theme_stylebox_override("panel",style("panel",14)); return p

func style(token:String,radius:int) -> StyleBoxFlat:
	var s=StyleBoxFlat.new(); s.bg_color=appearance.token(token); s.border_color=appearance.token("border"); s.set_border_width_all(1); s.set_corner_radius_all(radius); s.set_content_margin_all(10); return s

func label(text:String,font_size:int,color:String="text") -> Label:
	var l=Label.new(); l.text=text; l.add_theme_font_size_override("font_size",font_size); l.add_theme_font_override("font",Bold if font_size>=19 else Regular); l.add_theme_color_override("font_color",appearance.token(color)); l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; return l

func button(text:String,route:String,selected:bool) -> Button:
	var b=Button.new(); b.text=text; b.alignment=HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size.y=40; b.clip_text=true
	b.add_theme_font_size_override("font_size",13)
	b.add_theme_color_override("icon_normal_color",appearance.token("text")); b.add_theme_color_override("icon_hover_color",appearance.token("highlight"))
	b.set_meta("route",route)
	b.add_theme_stylebox_override("normal",style("selected_navigation" if selected else "panel",9)); b.add_theme_stylebox_override("hover",style("button",9)); b.add_theme_color_override("font_color",appearance.token("text"))
	if not selected:
		var transparent=style("panel",9); transparent.bg_color=Color.TRANSPARENT; transparent.set_border_width_all(0); transparent.set_content_margin_all(5); b.add_theme_stylebox_override("normal",transparent)
	if context.navigation.has(route): b.pressed.connect(context.navigation[route])
	return b
