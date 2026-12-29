extends Control
## The community dashboard's frame: navigation rail, header strip and the centre content area.
var Regular=preload("fonts/DejaVuSans.ttf")
var Bold=preload("fonts/DejaVuSans-Bold.ttf")
const FriendsRail=preload("friends_rail.gd")
## The header strip never takes more than this share of the screen's height.
const STRIP_MAX_SHARE:=0.22

var context:Dictionary
var center:=VBoxContainer.new()
var columns:HBoxContainer
var left:PanelContainer
var right:PanelContainer
## The app's game style (scripts/screens/game_style.gd) when the app gives one: the dashboard
## then uses the in-game iron look. Without it the zodiac theme colours are used.
var iron
var page:VBoxContainer
var appearance
var margins:MarginContainer
const BASE_MARGIN:=12
## Seconds between unread-count refreshes while the community is open.
const COUNT_SECONDS:=5.0
## Route -> its count badge (Label), for MESSAGES, NOTIFICATIONS and the FRIENDS menu entry.
var _badges:Dictionary={}
var _count_left:=0.0

func _ready():
	name="CommunityShell"
	appearance=context.appearance
	Regular.multichannel_signed_distance_field=true
	Bold.multichannel_signed_distance_field=true
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	iron=context.get("style")
	if iron!=null:
		iron.backdrop(self,false,iron.scene_art("menu"))
	else:
		var background=ColorRect.new()
		background.color=token("background")
		background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(background)
	margins=MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_margins()
	add_child(margins)
	page=VBoxContainer.new()
	page.add_theme_constant_override("separation",8)
	margins.add_child(page)
	# The chosen zodiac header as a slim strip across the top, on every page.
	var pinned:=_header_strip()
	# Top bar: the game logo (or wordmark), RETURN TO GAME while a character is in play, the
	# search, messenger, notifications and settings shortcuts (with unread counts) and the
	# account menu.
	var bar=PanelContainer.new()
	bar.name="TopBar"
	bar.add_theme_stylebox_override("panel",window("panel",12))
	page.add_child(bar)
	var nav=HBoxContainer.new()
	nav.add_theme_constant_override("separation",8)
	bar.add_child(nav)
	var logo_art=iron.logo() if iron!=null else null
	if logo_art!=null:
		var logo=TextureRect.new()
		logo.name="Logo"
		logo.texture=logo_art
		logo.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT
		logo.custom_minimum_size=Vector2(170,40)
		nav.add_child(logo)
		nav.add_child(_spacer())
	else:
		var brand=label(str(context.get("brand","IRONCLAD")),26)
		brand.name="Brand"
		brand.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		nav.add_child(brand)
		if iron!=null: brand.add_theme_font_override("font",iron.title_font(6)); iron.label(brand,"title",4)
	var back_to_game=context.get("return_to_game")
	if back_to_game is Callable:
		var resume=Button.new()
		resume.name="ReturnToGame"
		resume.text="RETURN TO GAME"
		resume.custom_minimum_size=Vector2(190,40)
		resume.focus_mode=Control.FOCUS_NONE
		resume.pressed.connect(back_to_game)
		if iron!=null: iron.button(resume)
		nav.add_child(resume)
	for item in [["⌕","Search","SEARCH"],["☏","Messenger","MESSAGES"],["♧","Notifications","NOTIFICATIONS"],["⚙","Settings","SETTINGS"]]:
		var b=button("",item[2],false)
		b.icon=load("res://modules/community-dashboard/assets/"+item[2].to_lower()+".svg")
		b.tooltip_text=item[1]
		b.custom_minimum_size=Vector2(40,40)
		b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
		if iron!=null: iron.button(b,true); b.add_theme_color_override("icon_normal_color",iron.TEXT); b.add_theme_color_override("icon_hover_color",iron.TITLE)
		nav.add_child(b)
		_badges[item[2]]=_badge(b)
	nav.add_child(_account_menu())
	var close_page=context.get("close")
	if close_page is Callable:
		var shut=Button.new()
		shut.name="CloseCommunity"
		shut.text="✕"
		shut.tooltip_text="Close the community"
		shut.custom_minimum_size=Vector2(40,40)
		shut.focus_mode=Control.FOCUS_NONE
		shut.add_theme_font_size_override("font_size",18)
		shut.pressed.connect(close_page)
		if iron!=null: iron.button(shut,true); shut.add_theme_color_override("font_color",iron.TITLE)
		nav.add_child(shut)
	var column_scroll=ScrollContainer.new()
	column_scroll.name="ColumnViewport"
	column_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	column_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	page.add_child(column_scroll)
	columns=HBoxContainer.new()
	columns.name="ThreeColumns"
	columns.custom_minimum_size.x=540
	columns.add_theme_constant_override("separation",8)
	columns.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	columns.size_flags_vertical=Control.SIZE_EXPAND_FILL
	column_scroll.add_child(columns)
	left=rail()
	left.name="ProfileRail"
	columns.add_child(left)
	var left_scroll=ScrollContainer.new()
	left_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(left_scroll)
	var menu=VBoxContainer.new()
	menu.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	menu.add_theme_constant_override("separation",6)
	left_scroll.add_child(menu)
	# The identity card when a module provides one ("social.identity"), else the plain account card.
	var card=context.ui_factory.call("social.identity",context)
	if card!=null:
		menu.add_child(card)
	else:
		var avatar=PanelContainer.new()
		avatar.custom_minimum_size.y=92
		avatar.add_theme_stylebox_override("panel",style("card",16))
		menu.add_child(avatar)
		var portrait=context.ui_factory.call("profile.avatar",context)
		if portrait!=null:
			portrait.tooltip_text="Account portrait · change it in Profile"
			avatar.add_child(portrait)
		else:
			var symbol=label(str(context.account.get("username","S")).left(1).to_upper(),36,"highlight")
			symbol.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			avatar.add_child(symbol)
		var identity=label(_shown_name("Survivor"),19)
		identity.name="ProfileUsername"
		menu.add_child(identity)
		var rank=label(str(context.account.get("rank","Player")),13,"muted")
		menu.add_child(rank)
		var id_button=button(str(context.account.get("user_id","")),"PROFILE",false)
		id_button.add_theme_font_size_override("font_size",12)
		id_button.custom_minimum_size.y=26
		menu.add_child(id_button)
		var own_presence=label("● Online",13,"highlight")
		own_presence.add_theme_color_override("font_color",Color("#087D55") if appearance.resolved()=="light" else Color("#16D598"))
		menu.add_child(own_presence)
	menu.add_child(HSeparator.new())
	for item in [["⌂ Home","HOME"],["♙ Profile","PROFILE"],["♧ Friends","FRIENDS"],["☏ Messenger","MESSAGES"],["♧ Groups","GROUPS"],["◷ Events","EVENTS"],["⚙ Settings","SETTINGS"]]:
		var nav_button=button(item[0].substr(item[0].find(" ")+1),item[1],str(context.get("section","HOME"))==item[1])
		nav_button.icon=load("res://modules/community-dashboard/assets/"+("friends" if item[1]=="GROUPS" else item[1].to_lower())+".svg")
		nav_button.add_theme_constant_override("icon_max_width",18)
		menu.add_child(nav_button)
		if item[1]=="FRIENDS": _badges["FRIENDS"]=_badge(nav_button)
	menu.add_child(button("Log out","LOGOUT",false))
	var middle=PanelContainer.new()
	middle.name="ActivityPanel"
	middle.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	middle.add_theme_stylebox_override("panel",window("panel",14))
	columns.add_child(middle)
	var scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	middle.add_child(scroll)
	center.name="PageContent"
	center.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation",10)
	scroll.add_child(center)
	# Without a strip for this header, Home opens with the whole banner instead (scrolls with the feed).
	if not pinned and str(context.get("section","HOME"))=="HOME": _header_banner(center)
	right=rail()
	right.name="FriendsRail"
	columns.add_child(right)
	var right_scroll=ScrollContainer.new()
	right_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(right_scroll)
	# Find a player, friend requests, friends with their menus, then the modules' panels.
	var friends_column=FriendsRail.new()
	friends_column.context=context
	friends_column.shell=self
	right_scroll.add_child(friends_column)
	var footer=label("Community" if iron!=null else "Community • "+appearance.definition().label,11,"muted")
	page.add_child(footer)
	get_viewport().size_changed.connect(_resize)
	_resize()
	context.content_ready.call(center)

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

func _process(delta:float) -> void:
	_count_left-=delta
	if _count_left<=0.0:
		_count_left=COUNT_SECONDS
		_show_counts()


## Puts the unread counts on their badges (hidden at zero; "99+" past 99).
func _show_counts() -> void:
	var counts=context.get("counts")
	var known:Dictionary=counts.call() if counts is Callable else {}
	for route in _badges:
		var badge:Label=_badges[route]
		var count:=int(known.get(route,0))
		badge.text="99+" if count>99 else str(count)
		badge.visible=count>0


## A small count in the button's top-right corner.
func _badge(owner:Control) -> Label:
	var badge=Label.new()
	badge.name="Badge"
	badge.visible=false
	badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	badge.add_theme_font_size_override("font_size",11)
	badge.add_theme_color_override("font_color",Color.WHITE)
	badge.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var dot=StyleBoxFlat.new()
	dot.bg_color=Color("#c8283a")
	dot.set_corner_radius_all(9)
	dot.content_margin_left=5
	dot.content_margin_right=5
	badge.add_theme_stylebox_override("normal",dot)
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.offset_left=-20
	badge.offset_top=-4
	badge.offset_right=4
	badge.offset_bottom=14
	owner.add_child(badge)
	return badge


## The slim header strip pinned above the top bar, the whole picture at its own shape (it grows
## and shrinks with the width, never cropped or stretched). False when this header has none.
func _header_strip() -> bool:
	var path:String=appearance.strip_path() if appearance!=null and appearance.has_method("strip_path") else ""
	if path.is_empty():
		return false
	var strip=TextureRect.new()
	strip.name="HeaderStrip"
	strip.texture=load(path)
	# The whole picture at its own shape across the column, but never taller than
	# STRIP_MAX_SHARE of the screen (short phone screens): then it is drawn narrower and
	# centred, still whole, never cropped or stretched.
	strip.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	strip.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	strip.resized.connect(func(): _fit_strip(strip))
	strip.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	strip.mouse_filter=Control.MOUSE_FILTER_STOP
	strip.tooltip_text="Header art · change it in Settings"
	strip.gui_input.connect(func(event): if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT: go("SETTINGS"))
	page.add_child(strip)
	return true


## Sets the strip's height from its width and the picture's shape, capped by the screen height.
static func _fit_strip(strip:TextureRect) -> void:
	if strip.texture==null or strip.texture.get_width()<=0:
		return
	var shape:float=float(strip.texture.get_height())/float(strip.texture.get_width())
	var most:float=strip.get_viewport_rect().size.y*STRIP_MAX_SHARE
	var tall:=floorf(minf(strip.size.x*shape,most))
	if absf(strip.custom_minimum_size.y-tall)>=1.0:
		strip.custom_minimum_size.y=tall


## The chosen zodiac header, the whole picture across the column at its own shape (never
## cropped, squashed or stretched). Tapping it opens Settings to choose another.
func _header_banner(column:Control) -> void:
	var path:String=appearance.header_path() if appearance!=null and appearance.has_method("header_path") else ""
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var banner=TextureRect.new()
	banner.name="HeaderBanner"
	banner.texture=load(path)
	banner.expand_mode=TextureRect.EXPAND_FIT_HEIGHT_PROPORTIONAL
	banner.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	banner.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	banner.mouse_filter=Control.MOUSE_FILTER_STOP
	banner.tooltip_text="Header art · change it in Settings"
	banner.gui_input.connect(func(event): if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT: go("SETTINGS"))
	column.add_child(banner)


## Your name with a menu: profile, privacy, your status (when the presence module is on),
## settings and sign out.
## The account's display name when it has one (in Single Player, the character being played),
## otherwise its username.
func _shown_name(fallback: String) -> String:
	var account: Dictionary = context.get("account", {})
	var shown := str(account.get("display_name", ""))
	return shown if not shown.is_empty() else str(account.get("username", fallback))


func _account_menu() -> MenuButton:
	var account=MenuButton.new()
	account.name="AccountMenu"
	account.flat=false
	account.focus_mode=Control.FOCUS_NONE
	account.text=_shown_name("Account")+"  ▾"
	account.custom_minimum_size=Vector2(120,40)
	account.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	if iron!=null: iron.button(account,true)
	var popup:=account.get_popup()
	var actions:Array=[["View profile",func(): go("PROFILE")],["Privacy",func(): go("PROFILE")]]
	var status=context.ui_factory.call("account.status",context)
	if status is Dictionary and status.get("states") is Array and status.get("set") is Callable:
		for state in status.states:
			var chosen:String=str(state)
			actions.append([("● " if chosen==str(status.get("current","")) else "   ")+"Status: "+chosen.capitalize(),func(): status.set.call(chosen)])
	actions.append(["Settings",func(): go("SETTINGS")])
	if context.get("sign_out") is Callable: actions.append(["Sign out",context.sign_out])
	for index in actions.size():
		popup.add_item(actions[index][0],index)
	popup.id_pressed.connect(func(id:int): actions[id][1].call())
	account.set_meta("actions",actions.map(func(a): return a[0]))
	return account


func go(route:String) -> void:
	var navigation=context.get("navigation",{})
	if navigation is Dictionary and navigation.get(route) is Callable: navigation[route].call()


func _apply_margins():
	var sizes:=safe_margins(DisplayServer.get_display_safe_area(),DisplayServer.screen_get_size(),BASE_MARGIN)
	for edge in sizes: margins.add_theme_constant_override("margin_"+edge,sizes[edge])

func _resize():
	_apply_margins()
	var pixels=Vector2(get_window().size)
	var visible=get_viewport_rect().size
	var factor=visible.x/maxf(pixels.x,1)
	scale=Vector2(factor,factor)
	size=visible/factor
	var small=size.x<760
	left.custom_minimum_size.x=clampf(size.x*0.22,108,222)
	right.custom_minimum_size.x=clampf(size.x*0.22,112,224)
	# Identical three-column structure at every size; only token sizes change.
	var theme=Theme.new()
	theme.default_font=Regular
	theme.default_font_size=14 if small else 16
	theme.set_color("font_color","Label",token("text"))
	theme.set_color("font_color","Button",token("text"))
	theme.set_color("font_color","LineEdit",token("text"))
	theme.set_stylebox("normal","LineEdit",style("card",8))
	for type in ["Button","OptionButton","CheckBox","LineEdit","TextEdit"]:
		theme.set_color("font_color",type,token("text"))
		theme.set_color("font_hover_color",type,token("text"))
		theme.set_color("font_pressed_color",type,token("text"))
		theme.set_color("font_disabled_color",type,token("muted"))
		theme.set_color("font_placeholder_color",type,token("muted"))
		theme.set_color("caret_color",type,token("text"))
		theme.set_stylebox("normal",type,style("card",8))
		theme.set_stylebox("hover",type,style("button",8))
		theme.set_stylebox("pressed",type,style("selected_navigation",8))
		var focus=style("card",8)
		focus.bg_color=Color.TRANSPARENT
		focus.border_color=token("highlight")
		theme.set_stylebox("focus",type,focus)
	theme.set_stylebox("panel","PopupMenu",style("card",8))
	theme.set_color("font_color","PopupMenu",token("text"))
	theme.set_stylebox("hover","PopupMenu",style("button",6))
	theme.set_color("font_hover_color","PopupMenu",token("text"))
	self.theme=theme

## A window box: the game's framed window border in the iron look, else the theme panel.
func window(role:String,radius:int) -> StyleBox:
	return iron.window_style(14) if iron!=null else style(role,radius)

## A gap that pushes what follows to the right end of a row.
func _spacer() -> Control:
	var gap=Control.new()
	gap.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return gap

func rail() -> PanelContainer:
	var p=PanelContainer.new()
	p.add_theme_stylebox_override("panel",window("panel",14))
	return p

## A colour by theme token name. In the iron look the tokens map onto the game palette.
func token(name:String) -> Color:
	if iron!=null:
		match name:
			"text": return iron.TEXT
			"muted": return iron.MUTED
			"highlight": return iron.TITLE
			"border": return iron.EDGE
			"panel": return Color(iron.IRON,0.92)
			"card": return Color("#0b0c0e")
			"button": return iron.IRON_LIT
			"selected_navigation": return Color("#3a2f1c")
			"background": return iron.SHADOW
			"on_accent": return iron.SHADOW
	return appearance.token(name)

func style(role:String,radius:int) -> StyleBoxFlat:
	var s=StyleBoxFlat.new()
	s.bg_color=token(role)
	s.border_color=token("border")
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(10)
	if iron!=null:
		# Square iron plates: 2 px edges, lit gold on hover and on the open page.
		s.set_corner_radius_all(3)
		s.set_border_width_all(2)
		if role in ["button","selected_navigation"]: s.border_color=iron.EDGE_LIT
		elif role=="card": s.border_color=Color("#4a453e")
	return s

func label(text:String,font_size:int,color:String="text") -> Label:
	var l=Label.new()
	l.text=text
	l.add_theme_font_size_override("font_size",font_size)
	l.add_theme_font_override("font",Bold if font_size>=19 else Regular)
	l.add_theme_color_override("font_color",token(color))
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return l

func button(text:String,route:String,selected:bool) -> Button:
	var b=Button.new()
	b.text=text
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y=40
	b.clip_text=true
	b.add_theme_font_size_override("font_size",13)
	b.add_theme_color_override("icon_normal_color",token("text"))
	b.add_theme_color_override("icon_hover_color",token("highlight"))
	b.set_meta("route",route)
	b.add_theme_stylebox_override("normal",style("selected_navigation" if selected else "panel",9))
	b.add_theme_stylebox_override("hover",style("button",9))
	b.add_theme_color_override("font_color",token("text"))
	if not selected:
		var transparent=style("panel",9)
		transparent.bg_color=Color.TRANSPARENT
		transparent.set_border_width_all(0)
		transparent.set_content_margin_all(5)
		b.add_theme_stylebox_override("normal",transparent)
	if context.navigation.has(route): b.pressed.connect(context.navigation[route])
	return b
