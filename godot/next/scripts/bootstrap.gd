extends Node3D

const PluginRegistryType = preload("res://scripts/plugin_registry.gd")
const ServerSessionType = preload("res://scripts/server_session.gd")
const SocialServiceType = preload("res://scripts/social_service.gd")
const CharacterServiceType = preload("res://scripts/character_service.gd")
const AuthServiceType = preload("res://scripts/auth_service.gd")
const EventBusType = preload("res://scripts/event_bus.gd")
const ModuleManagerType = preload("res://scripts/module_manager.gd")
const UpdateServiceType = preload("res://scripts/update_service.gd")
const RemoteAuthServiceType = preload("res://scripts/remote_auth_service.gd")
const CLIENT_VERSION := "0.1.0"

enum Screen { TITLE, LOGIN, HOME, GAME_SELECT, SERVER, CHARACTER, GAME }

var appearance = preload("res://scripts/appearance_service.gd").new()
var screen := Screen.TITLE
var ui := CanvasLayer.new()
var content := VBoxContainer.new()
var player := CharacterBody3D.new()
var camera := Camera3D.new()
var world_root := Node3D.new()
var status := Label.new()
var selected_class := "Warrior"
var selected_server := "Eternal"
var feed_visibility := "friends"
var touch_move := Vector2.ZERO
var movement_enabled := false
var registry := PluginRegistryType.new()
var server_session := ServerSessionType.new()
var social := SocialServiceType.new()
var characters := CharacterServiceType.new()
var auth := AuthServiceType.new()
var event_bus:IroncladEventBus
var module_manager:ModuleManager
var update_service
var remote_auth
var pending_auth_message:Label
var pending_auth_mode := ""
var pending_auth_username := ""
var pending_auth_password := ""

func _ready():
	event_bus=EventBusType.new()
	module_manager=ModuleManagerType.new(event_bus)
	update_service=UpdateServiceType.new()
	add_child(update_service)
	remote_auth=RemoteAuthServiceType.new(); add_child(remote_auth); remote_auth.completed.connect(_remote_auth_completed)
	remote_auth.restore_session()
	update_service.mandatory_update.connect(_show_required_update)
	register_core_modules()
	register_manifests()
	add_child(world_root)
	build_world()
	add_child(camera)
	camera.current = true
	camera.fov = 55.0
	add_child(ui)
	show_title()
	call_deferred("_check_updates_on_start")

func _check_updates_on_start():
	update_service.server_url=remote_auth.api_url
	# Network failure is non-blocking; the client remains playable offline.
	if DisplayServer.get_name() == "headless":
		return
	update_service.check_for_updates()

func _remote_auth_completed(result:Dictionary):
	update_service.server_url=remote_auth.api_url
	var path=str(result.get("path",""))
	if path=="/v1/auth/register" and pending_auth_mode=="register":
		if pending_auth_message!=null: pending_auth_message.text=str(result.get("message","Account creation failed."))
		if not result.get("ok",false): return
		pending_auth_mode="login"; remote_auth.request_login(pending_auth_username,pending_auth_password)
		if pending_auth_message!=null: pending_auth_message.text="Account created. Signing in…"
		return
	if path=="/v1/auth/login" or path=="/v1/auth/session":
		if pending_auth_message!=null: pending_auth_message.text=str(result.get("message","Authentication failed."))
		if not result.get("ok",false): return
		auth.account=remote_auth.account; auth.session_token=remote_auth.session_token; pending_auth_message=null
		show_home(); remote_auth.load_profile(); remote_auth.list_friends(); remote_auth.list_characters(); return
	if not result.get("ok",false): return
	if result.has("profile"): social.profile=result.profile
	if result.has("friends"):
		social.friends=[]; social.profiles.clear()
		for friend in result.friends:
			var name=str(friend.get("username","")); if name.is_empty(): continue
			social.friends.append(name); social.profiles[name]=friend; social.presence[name]={"state":"online" if friend.get("online",false) else "offline","game":""}
	if result.has("requests"):
		social.friend_requests=[]
		for request in result.requests: social.receive_friend_request(str(request.get("username",request)))

func _show_required_update(version:String, _apk_url:String):
	clear_ui()
	var root=CenterContainer.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.add_child(root)
	var panel=PanelContainer.new(); panel.custom_minimum_size=Vector2(520,300); panel.add_theme_stylebox_override("panel",panel_style(appearance.color_for("#0d2437ee"),appearance.color_for("#d9a957"))); root.add_child(panel)
	content=VBoxContainer.new(); content.alignment=BoxContainer.ALIGNMENT_CENTER; content.add_theme_constant_override("separation",14); panel.add_child(content)
	add_title("UPDATE REQUIRED",28,appearance.color_for("#ffe2a0")); add_title("Version %s is required to continue playing." % version,15,appearance.color_for("#c6d5dc")); add_title("Approve the Android installer, then reopen Ironclad.",13,appearance.color_for("#75e5d5")); add_button("UPDATE NOW",update_service.open_apk_update); add_button("CHECK AGAIN",update_service.check_for_updates)

func register_core_modules():
	registry.register_plugin("core-ui", "0.1.0", ["ui_theme", "screen_flow"], self)
	registry.register_plugin("core-world", "0.1.0", ["world_generator", "navigation"], self)
	registry.register_plugin("core-social", "0.1.0", ["social_provider"], self)
	registry.register_plugin("core-server", "0.1.0", ["server_session"], self)
	registry.register_plugin("core-characters", "0.1.0", ["character_service"], characters)
	registry.register_plugin("core-auth", "0.1.0", ["auth_provider", "session"], auth)

func register_manifests():
	module_manager.initialize_catalog("res://modules/modules.json",{
		"core-auth":auth,
		"core-social":social,
		"core-world":self
	})

func panel_style(color: Color, border: Color) -> StyleBoxFlat:
	var style=StyleBoxFlat.new()
	style.bg_color=color
	style.border_color=border
	style.set_border_width_all(3)
	style.set_corner_radius_all(7)
	style.shadow_color=Color(0,0,0,0.55)
	style.shadow_size=10
	style.set_content_margin_all(22)
	return style

func control_style(color: Color, border: Color, radius:=6, border_width:=2) -> StyleBoxFlat:
	var style=StyleBoxFlat.new()
	style.bg_color=color
	style.border_color=border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(2)
	return style

func clear_ui():
	for child in ui.get_children():
		child.queue_free()

func add_version_label():
	var version=Label.new(); version.text="v%s  •  DEVELOPMENT" % CLIENT_VERSION; version.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT; version.add_theme_font_size_override("font_size",12); version.add_theme_color_override("font_color",appearance.color_for("#9eb6c0")); version.anchor_left=1.0; version.anchor_top=1.0; version.anchor_right=1.0; version.anchor_bottom=1.0; version.offset_left=-220; version.offset_top=-34; version.offset_right=-16; version.offset_bottom=-12; ui.add_child(version)

func show_title():
	screen=Screen.TITLE
	social.set_presence("offline")
	clear_ui()
	var root=CenterContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)
	var panel=PanelContainer.new()
	panel.custom_minimum_size=Vector2(520,320)
	panel.add_theme_stylebox_override("panel",panel_style(appearance.color_for("#0d2437ee"),appearance.color_for("#d9a957")))
	root.add_child(panel)
	add_version_label()
	content=VBoxContainer.new(); content.alignment=BoxContainer.ALIGNMENT_CENTER; content.add_theme_constant_override("separation",14); panel.add_child(content)
	add_title("IRONCLAD",36,appearance.color_for("#ffe2a0"))
	add_title("NEW WORLD",20,appearance.color_for("#75e5d5"))
	add_title("The last city. The wilderness is waiting.",15,appearance.color_for("#c6d5dc"))
	add_spacer(12)
	add_button("LOGIN",show_login)
	add_button("QUIT",func(): get_tree().quit())

func show_login():
	screen=Screen.LOGIN
	clear_ui()
	var root=CenterContainer.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.add_child(root)
	add_version_label()
	var panel=PanelContainer.new(); panel.custom_minimum_size=Vector2(480,530); panel.add_theme_stylebox_override("panel",panel_style(appearance.color_for("#0d2437ee"),appearance.color_for("#d9a957"))); root.add_child(panel)
	content=VBoxContainer.new(); content.add_theme_constant_override("separation",12); panel.add_child(content)
	add_title("IRONCLAD ACCOUNT",25,appearance.color_for("#ffe2a0"))
	add_title("Independent login • session protected",13,appearance.color_for("#75e5d5"))
	var server_url=LineEdit.new(); server_url.placeholder_text="Server URL (PC LAN address)"; server_url.text=remote_auth.api_url; server_url.custom_minimum_size.y=38; content.add_child(server_url)
	var user=LineEdit.new(); user.placeholder_text="Username"; user.text=auth.get_remembered_username(); user.custom_minimum_size.y=42; content.add_child(user)
	var passcode=LineEdit.new(); passcode.placeholder_text="Password"; passcode.secret=true; passcode.custom_minimum_size.y=42; content.add_child(passcode)
	var login_options=HBoxContainer.new(); login_options.add_theme_constant_override("separation",12); content.add_child(login_options)
	var remember_username=CheckBox.new(); remember_username.text="Remember username"; remember_username.button_pressed=not auth.get_remembered_username().is_empty(); login_options.add_child(remember_username)
	var remember_device=CheckBox.new(); remember_device.text="Remember this device"; remember_device.button_pressed=auth.can_quick_login(); login_options.add_child(remember_device)
	var message=Label.new(); message.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; message.add_theme_color_override("font_color",appearance.color_for("#ffcf88")); content.add_child(message)
	var sign_in=Button.new(); sign_in.text="SIGN IN"; sign_in.custom_minimum_size.y=44; sign_in.pressed.connect(func(): remote_auth.api_url=server_url.text.strip_edges().rstrip("/"); pending_auth_mode="login"; pending_auth_message=message; pending_auth_username=user.text; pending_auth_password=passcode.text; message.text="Connecting to account server…"; remote_auth.request_login(user.text,passcode.text)); content.add_child(sign_in)
	var quick_unlock=Button.new(); quick_unlock.text="USE BIOMETRIC / DEVICE UNLOCK"; quick_unlock.custom_minimum_size.y=42; quick_unlock.disabled=not auth.can_quick_login() and not auth.biometric_available(); quick_unlock.pressed.connect(func(): var result=auth.biometric_login() if auth.biometric_available() else auth.quick_login(); message.text=result.message; if result.ok: show_home()); content.add_child(quick_unlock)
	var unlock_hint=Label.new(); unlock_hint.text="Passwords are never stored. Device unlock uses a protected session token."; unlock_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; unlock_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; unlock_hint.add_theme_font_size_override("font_size",11); unlock_hint.add_theme_color_override("font_color",appearance.color_for("#9eb6c0")); content.add_child(unlock_hint)
	var links=HBoxContainer.new(); links.alignment=BoxContainer.ALIGNMENT_CENTER; links.add_theme_constant_override("separation",8); content.add_child(links)
	var register_button=Button.new(); register_button.text="REGISTER"; register_button.pressed.connect(show_register); links.add_child(register_button)
	var forgot_button=Button.new(); forgot_button.text="FORGOT PASSWORD"; forgot_button.pressed.connect(show_reset_password); links.add_child(forgot_button)
	add_button("BACK",show_title)

func show_register():
	clear_ui()
	var root=CenterContainer.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.add_child(root)
	var panel=PanelContainer.new(); panel.custom_minimum_size=Vector2(480,390); panel.add_theme_stylebox_override("panel",panel_style(appearance.color_for("#0d2437ee"),appearance.color_for("#d9a957"))); root.add_child(panel)
	content=VBoxContainer.new(); content.add_theme_constant_override("separation",12); panel.add_child(content)
	add_title("CREATE IRONCLAD ACCOUNT",23,appearance.color_for("#ffe2a0"))
	var user=LineEdit.new(); user.placeholder_text="Username"; user.custom_minimum_size.y=42; content.add_child(user)
	var passcode=LineEdit.new(); passcode.placeholder_text="Password (6+ characters)"; passcode.secret=true; passcode.custom_minimum_size.y=42; content.add_child(passcode)
	var confirm=LineEdit.new(); confirm.placeholder_text="Confirm password"; confirm.secret=true; confirm.custom_minimum_size.y=42; content.add_child(confirm)
	var message=Label.new(); message.text="Username: 3+ characters • Password: 6+ characters"; message.custom_minimum_size.y=34; message.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; message.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; message.add_theme_font_size_override("font_size",12); message.add_theme_color_override("font_color",appearance.color_for("#ffcf88")); content.add_child(message)
	var create=Button.new(); create.text="CREATE ACCOUNT"; create.custom_minimum_size.y=52; create.focus_mode=Control.FOCUS_ALL; create.pressed.connect(func(): attempt_register(user,passcode,confirm,message)); content.add_child(create)
	add_button("BACK TO SIGN IN",show_login)

func attempt_register(user:LineEdit, passcode:LineEdit, confirm:LineEdit, message:Label):
	if user.text.strip_edges().length()<3:
		message.text="Username must be at least 3 characters."
		return
	if passcode.text.length()<6:
		message.text="Password must be at least 6 characters."
		return
	if passcode.text!=confirm.text:
		message.text="Passwords do not match."
		return
	pending_auth_mode="register"; pending_auth_message=message; pending_auth_username=user.text; pending_auth_password=passcode.text; message.text="Creating account on server…"; remote_auth.request_register(user.text,passcode.text)

func show_reset_password():
	clear_ui()
	var root=CenterContainer.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.add_child(root)
	var panel=PanelContainer.new(); panel.custom_minimum_size=Vector2(480,330); panel.add_theme_stylebox_override("panel",panel_style(appearance.color_for("#0d2437ee"),appearance.color_for("#d9a957"))); root.add_child(panel)
	content=VBoxContainer.new(); content.add_theme_constant_override("separation",12); panel.add_child(content)
	add_title("RESET PASSWORD",25,appearance.color_for("#ffe2a0"))
	add_title("Enter your Ironclad username.",14,appearance.color_for("#c6d5dc"))
	var user=LineEdit.new(); user.placeholder_text="Username"; user.custom_minimum_size.y=42; content.add_child(user)
	var message=Label.new(); message.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; message.add_theme_color_override("font_color",appearance.color_for("#ffcf88")); content.add_child(message)
	var reset=Button.new(); reset.text="REQUEST RESET LINK"; reset.custom_minimum_size.y=44; reset.pressed.connect(func(): message.text=auth.request_password_reset(user.text).message); content.add_child(reset)
	add_button("BACK TO SIGN IN",show_login)

func add_theme_header(page:VBoxContainer, section:String="", include_artwork:bool=true):
	# Shared chrome: theme artwork, navigation and spacing live in one place.
	if include_artwork:
		var artwork_path=appearance.header_path()
		if ResourceLoader.exists(artwork_path):
			var artwork=TextureRect.new(); artwork.texture=load(artwork_path); artwork.custom_minimum_size.y=180; artwork.size_flags_horizontal=Control.SIZE_EXPAND_FILL; artwork.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; artwork.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED; page.add_child(artwork)
	var header=HBoxContainer.new(); header.custom_minimum_size.y=70 if section.is_empty() else 58; header.add_theme_constant_override("separation",16); page.add_child(header)
	var brand=Label.new(); brand.text="IRONCLAD"; brand.add_theme_font_size_override("font_size",34 if section.is_empty() else 27); brand.add_theme_color_override("font_color",appearance.color_for("#ffe2a0")); header.add_child(brand)
	if not section.is_empty():
		var section_label=Label.new(); section_label.text="  /  "+section; section_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; section_label.add_theme_color_override("font_color",appearance.accent()); header.add_child(section_label)
	var tagline=Label.new(); tagline.text="COMMUNITY HUB"; tagline.add_theme_font_size_override("font_size",13); tagline.add_theme_color_override("font_color",appearance.color_for("#75e5d5")); tagline.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; header.add_child(tagline)
	var spacer=Control.new(); spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL; header.add_child(spacer)
	for item in ["HOME","MESSAGES","SETTINGS"]:
		var header_button=Button.new(); header_button.text=item; header_button.custom_minimum_size=Vector2(88,38); header_button.add_theme_font_size_override("font_size",13); header_button.add_theme_stylebox_override("normal",control_style(appearance.color_for("#123444"),appearance.color_for("#274f60"),6,1)); header_button.add_theme_stylebox_override("hover",control_style(appearance.color_for("#28647d"),appearance.accent(),6,1))
		if item=="HOME": header_button.pressed.connect(show_home)
		elif item=="MESSAGES": header_button.pressed.connect(show_messages)
		elif item=="SETTINGS": header_button.pressed.connect(show_settings)
		header.add_child(header_button)
	page.add_child(HSeparator.new())

func add_theme_footer(page:VBoxContainer):
	var footer=HBoxContainer.new(); footer.custom_minimum_size.y=30
	var label=Label.new(); label.text="IRONCLAD  •  Sharktooth Island  •  Community Hub"; label.add_theme_font_size_override("font_size",11); label.add_theme_color_override("font_color",appearance.color_for("#9eb6c0")); label.size_flags_horizontal=Control.SIZE_EXPAND_FILL; footer.add_child(label)
	var version=Label.new(); version.text="LIVE"; version.add_theme_font_size_override("font_size",11); version.add_theme_color_override("font_color",appearance.accent()); footer.add_child(version)
	page.add_child(footer)

func show_home():
	screen=Screen.HOME
	social.set_presence("online")
	clear_ui()
	var root=CenterContainer.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.add_child(root)
	var shell=PanelContainer.new(); shell.custom_minimum_size=Vector2(1040,600); shell.size_flags_horizontal=Control.SIZE_SHRINK_CENTER; shell.size_flags_vertical=Control.SIZE_SHRINK_CENTER; shell.add_theme_stylebox_override("panel",panel_style(appearance.color_for("#081f2bf7"),appearance.color_for("#d9a957"))); root.add_child(shell)
	var page=VBoxContainer.new(); page.add_theme_constant_override("separation",14); shell.add_child(page)
	add_theme_header(page)
	var columns=HBoxContainer.new(); columns.size_flags_vertical=Control.SIZE_EXPAND_FILL; columns.add_theme_constant_override("separation",14); page.add_child(columns)

	# Left rail: identity and navigation.
	var left=PanelContainer.new(); left.custom_minimum_size=Vector2(220,0); left.add_theme_stylebox_override("panel",control_style(appearance.color_for("#123444"),appearance.color_for("#274f60"),10,1)); columns.add_child(left)
	var left_box=VBoxContainer.new(); left_box.add_theme_constant_override("separation",12); left.add_child(left_box)
	var avatar=Label.new(); avatar.text="◉"; avatar.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; avatar.add_theme_font_size_override("font_size",52); avatar.add_theme_color_override("font_color",appearance.color_for("#ffe2a0")); left_box.add_child(avatar)
	var username=Label.new(); username.text=auth.account.get("username","kingdru"); username.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; username.add_theme_font_size_override("font_size",22); username.add_theme_color_override("font_color",appearance.color_for("#f2f5f3")); left_box.add_child(username)
	var user_id=Button.new(); user_id.text="ID  "+auth.format_user_id(auth.get_user_id()); user_id.custom_minimum_size.y=28; user_id.add_theme_font_size_override("font_size",13); user_id.add_theme_color_override("font_color",appearance.color_for("#ffe2a0")); user_id.add_theme_stylebox_override("normal",control_style(Color("#12344400"),Color("#12344400"),4,0)); user_id.tooltip_text="Open your player profile"; user_id.pressed.connect(show_profile); left_box.add_child(user_id)
	var online=Label.new(); online.text="●  "+social.presence_text("You"); online.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; online.add_theme_font_size_override("font_size",16); online.add_theme_color_override("font_color",Color("#13d99b")); left_box.add_child(online)
	left_box.add_child(HSeparator.new())
	for item in ["HOME","PROFILE","FRIENDS","GROUPS","EVENTS","GAMES","SETTINGS"]:
		var nav_button=Button.new(); nav_button.text=item; nav_button.alignment=HORIZONTAL_ALIGNMENT_LEFT; nav_button.custom_minimum_size.y=42; nav_button.add_theme_font_size_override("font_size",16); nav_button.add_theme_stylebox_override("normal",control_style(Color("#12344400"),Color("#12344400"),6,0));
		if item=="HOME": nav_button.pressed.connect(show_home)
		if item=="PROFILE": nav_button.pressed.connect(show_profile)
		if item=="FRIENDS": nav_button.pressed.connect(show_friends)
		if item=="GROUPS": nav_button.pressed.connect(func(): show_social_section("GROUPS","Groups and guild communities will appear here."))
		if item=="EVENTS": nav_button.pressed.connect(func(): show_social_section("EVENTS","Community events and tournaments will appear here."))
		if item=="GAMES": nav_button.pressed.connect(show_game_selection)
		if item=="SETTINGS": nav_button.pressed.connect(show_settings)
		left_box.add_child(nav_button)
	var logout=Button.new(); logout.text="LOG OUT"; logout.custom_minimum_size.y=42; logout.pressed.connect(sign_out); left_box.add_child(logout)

	# Center feed: composer and posts.
	var center=VBoxContainer.new(); center.size_flags_horizontal=Control.SIZE_EXPAND_FILL; center.custom_minimum_size.x=540; center.add_theme_constant_override("separation",12); columns.add_child(center)
	var composer=PanelContainer.new(); composer.custom_minimum_size.y=142; composer.add_theme_stylebox_override("panel",control_style(appearance.color_for("#123444"),appearance.color_for("#274f60"),10,1)); center.add_child(composer)
	var composer_box=VBoxContainer.new(); composer_box.add_theme_constant_override("separation",8); composer.add_child(composer_box)
	var prompt=LineEdit.new(); prompt.placeholder_text="What's on your mind?"; prompt.custom_minimum_size.y=48; prompt.add_theme_font_size_override("font_size",18); composer_box.add_child(prompt)
	var composer_line=HSeparator.new(); composer_box.add_child(composer_line)
	var composer_actions=HBoxContainer.new(); composer_actions.alignment=BoxContainer.ALIGNMENT_END; composer_box.add_child(composer_actions)
	var privacy=OptionButton.new(); privacy.add_item("Friends only"); privacy.add_item("Public"); privacy.selected=1 if feed_visibility=="public" else 0; privacy.item_selected.connect(func(index): feed_visibility="public" if index==1 else "friends"); composer_actions.add_child(privacy)
	var post=Button.new(); post.text="POST"; post.custom_minimum_size=Vector2(100,38); post.add_theme_font_size_override("font_size",16); post.add_theme_stylebox_override("normal",control_style(appearance.color_for("#28647d"),appearance.color_for("#ffe19a"),7,1)); post.pressed.connect(func(): social.create_post(auth.account.get("username","Survivor-01"),prompt.text,feed_visibility); prompt.text=""; show_home()); composer_actions.add_child(post)
	var feed_scroll=ScrollContainer.new(); feed_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL; center.add_child(feed_scroll)
	var feed=VBoxContainer.new(); feed.size_flags_horizontal=Control.SIZE_EXPAND_FILL; feed.add_theme_constant_override("separation",12); feed_scroll.add_child(feed)
	var feed_heading=Label.new(); feed_heading.text="HOME FEED  •  %s" % ("PUBLIC" if feed_visibility=="public" else "FRIENDS + PUBLIC"); feed_heading.add_theme_font_size_override("font_size",14); feed_heading.add_theme_color_override("font_color",appearance.color_for("#75e5d5")); feed.add_child(feed_heading)
	for item in social.get_feed(feed_visibility): add_social_card(feed,"%s  •  %s" % [item.author,item.age],item.body,item.visibility.to_upper())
	add_social_card(feed,"Server announcements  •  5m","Explore Foundry City and prepare for the wilderness.","SERVER")

	# Right rail: online friends and game launcher.
	var right=PanelContainer.new(); right.custom_minimum_size=Vector2(220,0); right.add_theme_stylebox_override("panel",control_style(appearance.color_for("#123444"),appearance.color_for("#274f60"),10,1)); columns.add_child(right)
	var right_box=VBoxContainer.new(); right_box.add_theme_constant_override("separation",10); right.add_child(right_box)
	var friends_title=Label.new(); friends_title.text="ONLINE FRIENDS"; friends_title.add_theme_font_size_override("font_size",18); friends_title.add_theme_color_override("font_color",appearance.color_for("#ffe2a0")); right_box.add_child(friends_title)
	for friend in social.friends:
		var friend_presence=social.get_presence(str(friend)); var friend_profile=social.get_profile(str(friend)); var friend_box=VBoxContainer.new(); right_box.add_child(friend_box); var friend_button=Button.new(); friend_button.text="●  "+str(friend); friend_button.alignment=HORIZONTAL_ALIGNMENT_LEFT; friend_button.add_theme_font_size_override("font_size",15); friend_button.add_theme_color_override("font_color",Color("#13d99b") if friend_presence.state!="offline" else Color("#788b93")); friend_button.add_theme_stylebox_override("normal",control_style(Color("#12344400"),Color("#12344400"),4,0)); friend_button.pressed.connect(func(): show_player_profile(str(friend))); friend_box.add_child(friend_button); var friend_id=Button.new(); friend_id.text="    ID  "+str(friend_profile.user_id)+"  •  "+social.presence_text(str(friend)); friend_id.alignment=HORIZONTAL_ALIGNMENT_LEFT; friend_id.add_theme_font_size_override("font_size",11); friend_id.add_theme_color_override("font_color",appearance.color_for("#9eb6c0")); friend_id.add_theme_stylebox_override("normal",control_style(Color("#12344400"),Color("#12344400"),4,0)); friend_id.pressed.connect(func(): show_player_profile(str(friend))); friend_box.add_child(friend_id)
	right_box.add_child(HSeparator.new())
	var games_title=Label.new(); games_title.text="MY GAMES"; games_title.add_theme_font_size_override("font_size",18); games_title.add_theme_color_override("font_color",appearance.color_for("#ffe2a0")); right_box.add_child(games_title)
	if social.my_games.is_empty():
		var empty_games=Label.new(); empty_games.text="No games added yet."; empty_games.add_theme_color_override("font_color",appearance.color_for("#9eb6c0")); right_box.add_child(empty_games)
	else:
		for game_id in social.my_games:
			var game_name=Label.new(); game_name.text="Ironclad New World" if game_id=="ironclad-new-world" else str(game_id); game_name.add_theme_font_size_override("font_size",17); right_box.add_child(game_name)
			var play=Button.new(); play.text="PLAY"; play.custom_minimum_size.y=48; play.add_theme_font_size_override("font_size",18); play.add_theme_stylebox_override("normal",control_style(appearance.color_for("#28647d"),appearance.color_for("#75e5d5"),8,1)); play.pressed.connect(show_game_selection); right_box.add_child(play)
	var browse=Button.new(); browse.text="BROWSE GAMES"; browse.custom_minimum_size.y=42; browse.pressed.connect(show_game_selection); right_box.add_child(browse)
	add_theme_footer(page)

func social_page(title:String) -> VBoxContainer:
	clear_ui(); var root=CenterContainer.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.add_child(root)
	var shell=PanelContainer.new(); shell.custom_minimum_size=Vector2(1040,600); shell.size_flags_horizontal=Control.SIZE_SHRINK_CENTER; shell.size_flags_vertical=Control.SIZE_SHRINK_CENTER; shell.add_theme_stylebox_override("panel",panel_style(appearance.color_for("#081f2bf7"),appearance.accent())); root.add_child(shell)
	var page=VBoxContainer.new(); page.add_theme_constant_override("separation",12); shell.add_child(page)
	add_theme_header(page,title,false); var columns=HBoxContainer.new(); columns.size_flags_vertical=Control.SIZE_EXPAND_FILL; columns.add_theme_constant_override("separation",14); page.add_child(columns)
	var left=PanelContainer.new(); left.custom_minimum_size=Vector2(220,0); left.add_theme_stylebox_override("panel",control_style(appearance.color_for("#123444"),appearance.color_for("#274f60"),10,1)); columns.add_child(left); var left_box=VBoxContainer.new(); left_box.add_theme_constant_override("separation",8); left.add_child(left_box)
	var avatar=Label.new(); avatar.text="◉"; avatar.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; avatar.add_theme_font_size_override("font_size",42); avatar.add_theme_color_override("font_color",appearance.color_for("#ffe2a0")); left_box.add_child(avatar); var name=Label.new(); name.text=auth.account.get("username","Survivor-01"); name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; name.add_theme_font_size_override("font_size",20); left_box.add_child(name); var id_button=Button.new(); id_button.text="ID  "+auth.format_user_id(auth.get_user_id()); id_button.pressed.connect(show_profile); id_button.add_theme_stylebox_override("normal",control_style(Color("#12344400"),Color("#12344400"),4,0)); left_box.add_child(id_button); left_box.add_child(HSeparator.new())
	for item in ["HOME","PROFILE","FRIENDS","GROUPS","EVENTS","GAMES","SETTINGS"]:
		var nav=Button.new(); nav.text=item; nav.alignment=HORIZONTAL_ALIGNMENT_LEFT; nav.custom_minimum_size.y=34; nav.add_theme_stylebox_override("normal",control_style(Color("#12344400"),Color("#12344400"),4,0));
		if item=="HOME": nav.pressed.connect(show_home)
		elif item=="PROFILE": nav.pressed.connect(show_profile)
		elif item=="FRIENDS": nav.pressed.connect(show_friends)
		elif item=="GROUPS": nav.pressed.connect(func(): show_social_section("GROUPS","Groups and guild communities."))
		elif item=="EVENTS": nav.pressed.connect(func(): show_social_section("EVENTS","Community events and tournaments."))
		elif item=="GAMES": nav.pressed.connect(show_game_selection)
		elif item=="SETTINGS": nav.pressed.connect(show_settings)
		left_box.add_child(nav)
	var center=VBoxContainer.new(); center.size_flags_horizontal=Control.SIZE_EXPAND_FILL; center.custom_minimum_size.x=540; center.add_theme_constant_override("separation",12); columns.add_child(center)
	var right=PanelContainer.new(); right.custom_minimum_size=Vector2(220,0); right.add_theme_stylebox_override("panel",control_style(appearance.color_for("#123444"),appearance.color_for("#274f60"),10,1)); columns.add_child(right); var right_box=VBoxContainer.new(); right_box.add_theme_constant_override("separation",8); right.add_child(right_box); var online=Label.new(); online.text="ONLINE FRIENDS"; online.add_theme_font_size_override("font_size",17); online.add_theme_color_override("font_color",appearance.color_for("#ffe2a0")); right_box.add_child(online)
	for friend in social.friends:
		var fp=social.get_profile(str(friend)); var f=Button.new(); f.text=str(friend)+"\nID  "+str(fp.user_id)+"\n"+social.presence_text(str(friend)); f.alignment=HORIZONTAL_ALIGNMENT_LEFT; f.add_theme_font_size_override("font_size",12); f.add_theme_stylebox_override("normal",control_style(Color("#12344400"),Color("#12344400"),4,0)); f.pressed.connect(func(): show_player_profile(str(friend))); right_box.add_child(f)
	right_box.add_child(HSeparator.new()); var games=Label.new(); games.text="MY GAMES"; games.add_theme_font_size_override("font_size",17); games.add_theme_color_override("font_color",appearance.color_for("#ffe2a0")); right_box.add_child(games); var games_info=Label.new(); games_info.text="No games added yet." if social.my_games.is_empty() else "Ironclad New World"; right_box.add_child(games_info); var browse=Button.new(); browse.text="BROWSE GAMES"; browse.pressed.connect(show_game_selection); right_box.add_child(browse)
	add_theme_footer(page)
	content=center
	return center

func show_social_section(title:String, description:String):
	var center=social_page(title); content=center; add_title(title,26,appearance.color_for("#ffe2a0")); add_title(description,15,appearance.color_for("#c6d5dc")); add_spacer(12); add_button("BACK TO COMMUNITY",show_home)

func sign_out():
	social.set_presence("offline")
	remote_auth.logout()
	auth.logout()
	show_title()

func show_profile():
	var center=social_page("PROFILE"); content=center; content.add_theme_constant_override("separation",12)
	add_title("PROFILE",28,appearance.color_for("#ffe2a0")); add_title(str(auth.account.get("username","Survivor-01")),22,appearance.color_for("#f2f5f3")); add_title("User ID  "+auth.format_user_id(auth.get_user_id()),15,appearance.color_for("#ffe2a0"))
	var status_edit=LineEdit.new(); status_edit.placeholder_text="Status"; status_edit.text=social.profile.get("status","Online"); status_edit.custom_minimum_size.y=42; content.add_child(status_edit)
	var bio=TextEdit.new(); bio.placeholder_text="Tell the community about yourself"; bio.text=social.profile.get("bio",""); bio.custom_minimum_size.y=120; content.add_child(bio)
	var privacy=OptionButton.new(); privacy.add_item("Friends only"); privacy.add_item("Public"); privacy.selected=1 if social.profile.get("privacy","public")=="public" else 0; content.add_child(privacy)
	var message=Label.new(); message.add_theme_color_override("font_color",appearance.color_for("#ffcf88")); content.add_child(message)
	var save=Button.new(); save.text="SAVE PROFILE"; save.pressed.connect(func():
		var result=social.update_profile(status_edit.text,bio.text); message.text=result.message
		if result.ok and remote_auth.session_token!="": remote_auth.save_profile(status_edit.text,bio.text,"public" if privacy.selected==1 else "friends")
	); content.add_child(save); add_button("BACK TO COMMUNITY",show_home)

func show_player_profile(player_id:String):
	if player_id=="You" or player_id==auth.account.get("username",""):
		show_profile(); return
	var profile=social.get_profile(player_id); var presence=social.get_presence(player_id)
	var center=social_page("PLAYER PROFILE"); content=center; content.add_theme_constant_override("separation",12)
	add_title("PLAYER PROFILE",26,appearance.color_for("#ffe2a0")); add_title(str(profile.username),23,appearance.color_for("#f2f5f3")); add_title("ID  "+str(profile.user_id),16,appearance.color_for("#ffe2a0")); add_title(social.presence_text(player_id),15,appearance.color_for("#75e5d5")); add_title(str(profile.bio),14,appearance.color_for("#c6d5dc"))
	var message=Label.new(); message.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; message.add_theme_color_override("font_color",appearance.color_for("#ffcf88")); content.add_child(message)
	var request=Button.new(); request.text="SEND FRIEND REQUEST"; request.disabled=player_id in social.friends; request.pressed.connect(func():
		var local_result=social.send_friend_request(player_id); message.text=local_result.message
		if local_result.ok and remote_auth.session_token!="": remote_auth.send_friend_request(player_id)
	); content.add_child(request)
	add_button("BACK TO COMMUNITY",show_home)

func show_friends():
	var center=social_page("FRIENDS"); content=center; content.add_theme_constant_override("separation",10); add_title("FRIENDS",28,appearance.color_for("#ffe2a0"))
	var message=Label.new(); message.add_theme_color_override("font_color",appearance.color_for("#ffcf88")); content.add_child(message)
	var lookup_row=HBoxContainer.new(); content.add_child(lookup_row); var lookup=LineEdit.new(); lookup.placeholder_text="Find a player by 7-digit User ID"; lookup.size_flags_horizontal=Control.SIZE_EXPAND_FILL; lookup_row.add_child(lookup); var find=Button.new(); find.text="VIEW PROFILE"; lookup_row.add_child(find); var add_by_id=Button.new(); add_by_id.text="ADD"; lookup_row.add_child(add_by_id)
	find.pressed.connect(func():
		var result=auth.find_account_by_user_id(lookup.text)
		if result.is_empty(): message.text="No player was found for that User ID."
		else: show_player_profile(result.username)
	)
	add_by_id.pressed.connect(func():
		var result=auth.find_account_by_user_id(lookup.text)
		if result.is_empty(): message.text="No player was found for that User ID."
		else: message.text=social.send_friend_request("%s (%s)" % [result.username,auth.format_user_id(result.user_id)]).message
	)
	var add_row=HBoxContainer.new(); content.add_child(add_row); var name=LineEdit.new(); name.placeholder_text="Player name"; name.size_flags_horizontal=Control.SIZE_EXPAND_FILL; add_row.add_child(name); var add=Button.new(); add.text="ADD FRIEND"; add.pressed.connect(func(): var result=social.add_friend(name.text); name.text=""; message.text=result.message; show_friends()); add_row.add_child(add)
	var requests_title=Label.new(); requests_title.text="FRIEND REQUESTS"; requests_title.add_theme_font_size_override("font_size",16); requests_title.add_theme_color_override("font_color",appearance.color_for("#ffe2a0")); content.add_child(requests_title)
	for request in social.friend_requests:
		var request_row=HBoxContainer.new(); var request_label=Label.new(); request_label.text=("Incoming from " if request.direction=="incoming" else "Pending to ")+str(request.from if request.direction=="incoming" else request.target); request_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL; request_row.add_child(request_label)
		if request.direction=="incoming":
			var accept=Button.new(); accept.text="ACCEPT"; accept.pressed.connect(func():
				var local_result=social.accept_friend_request(request.id); if remote_auth.session_token!="": remote_auth.respond_friend_request(str(request.from),true); show_friends()
			); request_row.add_child(accept)
			var decline=Button.new(); decline.text="REFUSE"; decline.pressed.connect(func():
				social.decline_friend_request(request.id); if remote_auth.session_token!="": remote_auth.respond_friend_request(str(request.from),false); show_friends()
			); request_row.add_child(decline)
		else:
			var pending=Label.new(); pending.text="PENDING"; pending.add_theme_color_override("font_color",appearance.color_for("#ffe2a0")); request_row.add_child(pending)
		content.add_child(request_row)
	for friend in social.friends:
		var friend_presence=social.get_presence(str(friend)); var friend_profile=social.get_profile(str(friend)); var row=HBoxContainer.new(); var details=VBoxContainer.new(); details.size_flags_horizontal=Control.SIZE_EXPAND_FILL; var label=Button.new(); label.text="●  %s  •  %s" % [friend,social.presence_text(str(friend))]; label.alignment=HORIZONTAL_ALIGNMENT_LEFT; label.add_theme_color_override("font_color",Color("#13d99b") if friend_presence.state!="offline" else Color("#788b93")); label.add_theme_stylebox_override("normal",control_style(Color("#12344400"),Color("#12344400"),4,0)); label.pressed.connect(func(): show_player_profile(str(friend))); details.add_child(label); var friend_id=Button.new(); friend_id.text="ID  "+str(friend_profile.user_id); friend_id.alignment=HORIZONTAL_ALIGNMENT_LEFT; friend_id.add_theme_font_size_override("font_size",11); friend_id.add_theme_color_override("font_color",appearance.color_for("#9eb6c0")); friend_id.add_theme_stylebox_override("normal",control_style(Color("#12344400"),Color("#12344400"),4,0)); friend_id.pressed.connect(func(): show_player_profile(str(friend))); details.add_child(friend_id); row.add_child(details); var chat=Button.new(); chat.text="MESSAGE"; chat.pressed.connect(func(): show_messages_to(str(friend))); row.add_child(chat); content.add_child(row)
	add_button("BACK TO COMMUNITY",show_home)

func show_messages_to(friend:String):
	show_messages(friend)

func show_messages(selected_friend:String=""):
	var center=social_page("MESSAGES"); content=center; content.add_theme_constant_override("separation",10); add_title("MESSAGES",28,appearance.color_for("#ffe2a0"))
	var target=LineEdit.new(); target.placeholder_text="Friend name"; target.text=selected_friend; content.add_child(target); var body=TextEdit.new(); body.placeholder_text="Write a message"; body.custom_minimum_size.y=110; content.add_child(body); var result=Label.new(); result.add_theme_color_override("font_color",appearance.color_for("#ffcf88")); content.add_child(result); var send=Button.new(); send.text="SEND MESSAGE"; send.pressed.connect(func(): result.text=social.send_message(target.text,body.text).message; body.text=""); content.add_child(send)
	for item in social.messages: add_social_card(content,"%s → %s  •  %s" % [item.from,item.to,item.age],item.body,"CHAT")
	add_button("BACK TO COMMUNITY",show_home)

func show_settings():
	var center=social_page("SETTINGS"); content=center; content.add_theme_constant_override("separation",14)
	add_title("SETTINGS",28,appearance.accent())
	add_title("Appearance",18,appearance.accent())
	var picker=OptionButton.new()
	for entry in appearance.THEMES:
		picker.add_item(entry[1])
		if entry[0]==appearance.selected:
			picker.select(picker.item_count-1)
	content.add_child(picker)
	var feedback=Label.new()
	content.add_child(feedback)
	picker.item_selected.connect(func(index):
		var result=appearance.select_theme(appearance.THEMES[index][0])
		if result==OK:
			show_settings()
		else:
			feedback.text="Unable to save appearance."
	)
	add_title("Client updates",18,appearance.accent())
	var update_feedback=Label.new(); update_feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; update_feedback.add_theme_color_override("font_color",appearance.color_for("#c6d5dc")); content.add_child(update_feedback)
	update_service.status_changed.connect(func(message): update_feedback.text=message)
	var check_updates=Button.new(); check_updates.text="CHECK FOR CONTENT UPDATES"; check_updates.pressed.connect(update_service.check_for_updates); content.add_child(check_updates)
	var reload_client=Button.new(); reload_client.text="RELOAD CLIENT"; reload_client.pressed.connect(func(): get_tree().reload_current_scene()); content.add_child(reload_client)
	add_button("BACK TO COMMUNITY",show_home)

func add_social_card(parent:Control, heading:String, body:String, action_text:String):
	var card=PanelContainer.new(); card.custom_minimum_size.y=92; card.add_theme_stylebox_override("panel",control_style(appearance.color_for("#1b2935"),appearance.color_for("#3f5968"),8,1)); parent.add_child(card)
	var box=VBoxContainer.new(); box.add_theme_constant_override("separation",4); card.add_child(box)
	var top=HBoxContainer.new(); box.add_child(top)
	var title=Label.new(); title.text=heading; title.add_theme_font_size_override("font_size",14); title.add_theme_color_override("font_color",appearance.color_for("#ffe2a0")); title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; top.add_child(title)
	var action=Label.new(); action.text=action_text; action.add_theme_font_size_override("font_size",11); action.add_theme_color_override("font_color",appearance.color_for("#75e5d5")); top.add_child(action)
	var text=Label.new(); text.text=body; text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; text.add_theme_color_override("font_color",appearance.color_for("#c6d5dc")); box.add_child(text)

func show_game_selection():
	screen=Screen.GAME_SELECT
	social.set_presence("online")
	var center=social_page("GAMES"); content=center; content.add_theme_constant_override("separation",10)
	add_title("SELECT GAME",28,appearance.color_for("#ffe2a0"))
	add_title("Choose an Ironclad experience connected to your account.",14,appearance.color_for("#c6d5dc"))
	var ironclad_card=PanelContainer.new(); ironclad_card.custom_minimum_size=Vector2(0,130); ironclad_card.add_theme_stylebox_override("panel",control_style(appearance.color_for("#28576b"),appearance.color_for("#ffe19a"),8,2)); content.add_child(ironclad_card)
	var ironclad_box=VBoxContainer.new(); ironclad_box.add_theme_constant_override("separation",6); ironclad_card.add_child(ironclad_box)
	var ironclad_title=Label.new(); ironclad_title.text="IRONCLAD NEW WORLD"; ironclad_title.add_theme_font_size_override("font_size",18); ironclad_title.add_theme_color_override("font_color",appearance.color_for("#ffe19a")); ironclad_box.add_child(ironclad_title)
	var ironclad_desc=Label.new(); ironclad_desc.text="Persistent third-person survival MMORPG"; ironclad_desc.add_theme_color_override("font_color",appearance.color_for("#c6d5dc")); ironclad_box.add_child(ironclad_desc)
	var ironclad_actions=HBoxContainer.new(); ironclad_box.add_child(ironclad_actions)
	var add_game=Button.new(); add_game.text="REMOVE FROM SHELF" if social.has_game("ironclad-new-world") else "ADD TO MY GAMES"; add_game.pressed.connect(toggle_game_shelf); ironclad_actions.add_child(add_game)
	var play_game=Button.new(); play_game.text="PLAY NOW"; play_game.disabled=not social.has_game("ironclad-new-world"); play_game.pressed.connect(show_server); ironclad_actions.add_child(play_game)
	var future=Button.new(); future.text="FUTURE IRONCLAD EXPERIENCES\nAdditional games can register here as independent modules\nCOMING SOON"; future.custom_minimum_size=Vector2(0,90); future.alignment=HORIZONTAL_ALIGNMENT_LEFT; future.disabled=true; future.add_theme_font_size_override("font_size",14); future.add_theme_stylebox_override("normal",control_style(appearance.color_for("#17232d"),appearance.color_for("#455763"),8,1)); content.add_child(future)
	add_button("BACK TO COMMUNITY",show_home)

func toggle_game_shelf():
	if social.has_game("ironclad-new-world"):
		social.remove_game("ironclad-new-world")
	else:
		social.add_game("ironclad-new-world")
	show_game_selection()

func show_server():
	screen=Screen.SERVER
	clear_ui()
	var root=CenterContainer.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.add_child(root)
	var panel=PanelContainer.new(); panel.custom_minimum_size=Vector2(620,480); panel.add_theme_stylebox_override("panel",panel_style(appearance.color_for("#0d2437ee"),appearance.color_for("#d9a957"))); root.add_child(panel)
	content=VBoxContainer.new(); content.add_theme_constant_override("separation",10); panel.add_child(content)
	add_title("SELECT WORLD",27,appearance.color_for("#ffe2a0"))
	add_title("Choose a ruleset before selecting your survivor.",14,appearance.color_for("#c6d5dc"))
	for server in [{"id":"Eternal","desc":"Permanent progression • Foundry City hub","status":"ONLINE  •  12 players"},{"id":"Seasonal","desc":"Fresh seasonal economy and progression","status":"ONLINE  •  4 players"},{"id":"Blitz","desc":"Accelerated PvP ruleset","status":"MAINTENANCE"},{"id":"Hardcore","desc":"One life • Graveyard records","status":"COMING SOON"}]:
		var row=Button.new(); row.text="%s\n%s\n%s" % [server.id,server.desc,server.status]; row.custom_minimum_size=Vector2(0,70); row.alignment=HORIZONTAL_ALIGNMENT_LEFT; row.add_theme_font_size_override("font_size",14); row.add_theme_stylebox_override("normal",control_style(Color("#17374a"),Color("#c99342"),7,2)); row.add_theme_stylebox_override("hover",control_style(appearance.color_for("#28576b"),appearance.color_for("#ffe19a"),7,2)); row.disabled=server.status=="MAINTENANCE" or server.status=="COMING SOON"; row.pressed.connect(func(): selected_server=server.id; show_character()); content.add_child(row)
	add_button("BACK TO GAME LIST",show_game_selection)

func show_character():
	screen=Screen.CHARACTER
	clear_ui()
	var root=CenterContainer.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.add_child(root)
	var panel=PanelContainer.new(); panel.custom_minimum_size=Vector2(560,520); panel.add_theme_stylebox_override("panel",panel_style(appearance.color_for("#0d2437ee"),appearance.color_for("#d9a957"))); root.add_child(panel)
	content=VBoxContainer.new(); content.add_theme_constant_override("separation",12); panel.add_child(content)
	add_title("CHOOSE YOUR SURVIVOR",25,appearance.color_for("#ffe2a0"))
	add_title("%s world • Class identity and equipment will be visible in-world." % selected_server,14,appearance.color_for("#c6d5dc"))
	for class_id in ["Warrior","Trojan","Archer","Mage","Paladin","Assassin"]:
		var button=Button.new(); button.text=class_id; button.custom_minimum_size.y=44; button.pressed.connect(func(): selected_class=class_id; show_game()); content.add_child(button)
	add_button("BACK TO WORLDS",show_server)

func show_game():
	screen=Screen.GAME
	social.set_presence("in_game","Ironclad New World")
	clear_ui()
	player.position=Vector3(0,0,4)
	player.velocity=Vector3.ZERO
	movement_enabled=true
	camera.position=player.position+Vector3(0,2.8,5.2)
	camera.look_at(player.position+Vector3.UP*0.78)
	var hud=Control.new(); hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.add_child(hud)
	var plate=PanelContainer.new(); plate.position=Vector2(20,20); plate.custom_minimum_size=Vector2(250,86); plate.add_theme_stylebox_override("panel",panel_style(Color("#0d2437e8"),appearance.color_for("#d9a957"))); hud.add_child(plate)
	var label=Label.new(); label.text="Survivor-01\nLEVEL 1  "+selected_class+"\nHP 100 / 100"; label.add_theme_font_size_override("font_size",17); plate.add_child(label)
	var hp_orb=preload("res://scripts/orb.gd").new(); hp_orb.title="HP"; hp_orb.tint=Color("#d84b55"); hp_orb.position=Vector2(112,645); hp_orb.z_index=4; hud.add_child(hp_orb)
	var mp_orb=preload("res://scripts/orb.gd").new(); mp_orb.title="MP"; mp_orb.tint=Color("#4a90e2"); mp_orb.position=Vector2(180,645); mp_orb.z_index=4; hud.add_child(mp_orb)
	var help=Label.new(); help.text="WASD / touch pad Move   •   E Interact"; help.position=Vector2(253,608); help.add_theme_color_override("font_color",appearance.color_for("#ffe2a0")); hud.add_child(help)
	build_touch_controls(hud)
	status.text="Foundry City  •  Safe settlement  •  World: Eternal"; status.position=Vector2(20,115); status.add_theme_color_override("font_color",appearance.color_for("#c6d5dc")); hud.add_child(status)
	add_hud_panel(hud,Vector2(1010,20),Vector2(250,150),"SHARKTOOTH ISLAND","MINIMAP\nFoundry City\nSafe settlement\nN  •  3,500m world")
	add_hud_panel(hud,Vector2(1010,185),Vector2(250,142),"PARTY","Solo expedition\nInvite players from Social\nWorld chat: connected")
	add_hud_panel(hud,Vector2(20,500),Vector2(290,100),"WORLD CHAT","[World] Welcome to Foundry City\n[System] Wilderness routes are open\n[Tip] Gather resources to craft")
	var action=PanelContainer.new(); action.position=Vector2(100,645); action.custom_minimum_size=Vector2(1080,64); var action_style=panel_style(Color("#0d2437f2"),appearance.color_for("#d9a957")); action_style.set_content_margin_all(5); action.add_theme_stylebox_override("panel",action_style); hud.add_child(action)
	var action_row=HBoxContainer.new(); action_row.add_theme_constant_override("separation",5); action_row.alignment=BoxContainer.ALIGNMENT_BEGIN; action.add_child(action_row)
	var orb_space=Control.new(); orb_space.custom_minimum_size.x=142; action_row.add_child(orb_space)
	for index in range(1,9):
		var slot=Button.new(); slot.text=str(index); slot.custom_minimum_size=Vector2(38,46); slot.alignment=HORIZONTAL_ALIGNMENT_CENTER; slot.add_theme_font_size_override("font_size",14); slot.add_theme_color_override("font_color",Color("#f6e7bf")); slot.add_theme_stylebox_override("normal",control_style(Color("#17374a"),Color("#c99342"),6,2)); slot.add_theme_stylebox_override("hover",control_style(appearance.color_for("#28576b"),appearance.color_for("#ffe19a"),6,2)); slot.add_theme_stylebox_override("pressed",control_style(Color("#102b3a"),appearance.color_for("#ffe19a"),6,2)); action_row.add_child(slot)
	var skill=Button.new(); skill.text="SKILL"; skill.custom_minimum_size=Vector2(58,46); skill.alignment=HORIZONTAL_ALIGNMENT_CENTER; skill.add_theme_font_size_override("font_size",10); skill.add_theme_stylebox_override("normal",control_style(appearance.color_for("#28576b"),appearance.color_for("#ffe19a"),6,2)); action_row.add_child(skill)
	for title in ["BAG","SKILLS","SOCIAL","SYSTEM"]:
		var utility=Button.new(); utility.text=title; utility.custom_minimum_size=Vector2(52,46); utility.alignment=HORIZONTAL_ALIGNMENT_CENTER; utility.add_theme_font_size_override("font_size",9); utility.add_theme_stylebox_override("normal",control_style(Color("#17374a"),Color("#c99342"),6,2)); utility.add_theme_stylebox_override("hover",control_style(appearance.color_for("#28576b"),appearance.color_for("#ffe19a"),6,2)); action_row.add_child(utility)

func add_hud_panel(parent:Control, position:Vector2, size:Vector2, title:String, body:String):
	var panel=PanelContainer.new(); panel.position=position; panel.custom_minimum_size=size; panel.add_theme_stylebox_override("panel",panel_style(Color("#0d2437e8"),appearance.color_for("#d9a957"))); parent.add_child(panel)
	var box=VBoxContainer.new(); box.add_theme_constant_override("separation",5); panel.add_child(box)
	var heading=Label.new(); heading.text=title; heading.add_theme_font_size_override("font_size",15); heading.add_theme_color_override("font_color",appearance.color_for("#ffe2a0")); box.add_child(heading)
	var label=Label.new(); label.text=body; label.add_theme_font_size_override("font_size",13); label.add_theme_color_override("font_color",appearance.color_for("#c6d5dc")); box.add_child(label)

func build_touch_controls(parent:Control):
	# Compact hold-to-move pad for Android clients without a physical keyboard.
	var pad=PanelContainer.new()
	pad.position=Vector2(320,560)
	pad.custom_minimum_size=Vector2(150,120)
	pad.add_theme_stylebox_override("panel",control_style(Color("#0d2437d9"),appearance.color_for("#d9a957"),10,2))
	parent.add_child(pad)
	var grid=GridContainer.new(); grid.columns=3; grid.add_theme_constant_override("h_separation",4); grid.add_theme_constant_override("v_separation",4); pad.add_child(grid)
	var blank_top=Control.new(); blank_top.custom_minimum_size=Vector2(42,32); grid.add_child(blank_top)
	add_move_button(grid,"▲",Vector2.UP)
	var blank_top_right=Control.new(); blank_top_right.custom_minimum_size=Vector2(42,32); grid.add_child(blank_top_right)
	add_move_button(grid,"◀",Vector2.LEFT)
	var center=Label.new(); center.text="MOVE"; center.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; center.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; center.custom_minimum_size=Vector2(42,32); center.add_theme_font_size_override("font_size",9); center.add_theme_color_override("font_color",appearance.color_for("#c6d5dc")); grid.add_child(center)
	add_move_button(grid,"▶",Vector2.RIGHT)
	var blank_bottom_left=Control.new(); blank_bottom_left.custom_minimum_size=Vector2(42,32); grid.add_child(blank_bottom_left)
	add_move_button(grid,"▼",Vector2.DOWN)
	var blank_bottom_right=Control.new(); blank_bottom_right.custom_minimum_size=Vector2(42,32); grid.add_child(blank_bottom_right)

func add_move_button(parent:Container, caption:String, direction:Vector2):
	var button=Button.new(); button.text=caption; button.custom_minimum_size=Vector2(42,32); button.add_theme_font_size_override("font_size",15); button.add_theme_stylebox_override("normal",control_style(Color("#17374a"),Color("#c99342"),6,1)); button.add_theme_stylebox_override("pressed",control_style(appearance.color_for("#28576b"),appearance.color_for("#ffe19a"),6,2))
	button.button_down.connect(func(): touch_move=direction)
	button.button_up.connect(func(): if touch_move==direction: touch_move=Vector2.ZERO)
	parent.add_child(button)

func add_title(text:String, size:int, color:Color):
	var label=Label.new(); label.text=text; label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; label.add_theme_font_size_override("font_size",size); label.add_theme_color_override("font_color",color); content.add_child(label)

func add_button(text:String, callback:Callable):
	var button=Button.new(); button.text=text; button.custom_minimum_size.y=46; button.pressed.connect(callback); content.add_child(button)

func add_spacer(amount:int):
	var spacer=Control.new(); spacer.custom_minimum_size.y=amount; content.add_child(spacer)

func mat(color:Color, emission:=false):
	var material=StandardMaterial3D.new(); material.albedo_color=color; material.roughness=0.8
	if emission: material.emission_enabled=true; material.emission=color; material.emission_energy_multiplier=0.4
	return material

func cube(pos:Vector3, size:Vector3, color:Color):
	var mesh=BoxMesh.new(); mesh.size=size
	var instance=MeshInstance3D.new(); instance.mesh=mesh; instance.position=pos; instance.material_override=mat(color); world_root.add_child(instance)

func cylinder(pos:Vector3, height:float, radius:float, color:Color):
	var mesh=CylinderMesh.new(); mesh.height=height; mesh.top_radius=radius; mesh.bottom_radius=radius; mesh.radial_segments=8
	var instance=MeshInstance3D.new(); instance.mesh=mesh; instance.position=pos; instance.material_override=mat(color); world_root.add_child(instance)

func sphere(pos:Vector3, radius:float, color:Color):
	var mesh=SphereMesh.new(); mesh.radius=radius; mesh.height=radius*2.0; mesh.radial_segments=8; mesh.rings=4
	var instance=MeshInstance3D.new(); instance.mesh=mesh; instance.position=pos; instance.material_override=mat(color); world_root.add_child(instance)

func building(pos:Vector3, size:Vector3, wall:Color, roof:Color, windows:=true):
	cube(pos+Vector3.UP*size.y*0.5,size,wall)
	cube(pos+Vector3.UP*(size.y+0.12),Vector3(size.x+0.22,0.18,size.z+0.22),roof)
	# Standard human door: 0.9m wide by 2.1m high. The building shell
	# remains tall enough for an 8–10ft interior ceiling.
	cube(pos+Vector3(0,1.05,size.z*0.5+0.02),Vector3(0.9,2.1,0.06),Color("#26343a"))
	cube(pos+Vector3(0,0.04,size.z*0.5+0.08),Vector3(1.08,0.08,0.22),Color("#b38a52"))
	if windows:
		for x in [-0.3,0.3]:
			cube(pos+Vector3(x*size.x,size.y*0.58,size.z*0.5+0.015),Vector3(0.25,0.3,0.03),Color("#f6c96b"))
			cube(pos+Vector3(size.x*0.5+0.015,size.y*0.58,x*size.z),Vector3(0.03,0.3,0.25),Color("#f6c96b"))

func tree(pos:Vector3):
	cylinder(pos+Vector3.UP*0.7,1.4,0.11,Color("#6b4933"))
	sphere(pos+Vector3.UP*1.55,0.6,Color("#4f9862"))
	sphere(pos+Vector3(-0.3,1.45,0.05),0.42,Color("#6caf68"))

func street_lamp(pos:Vector3):
	cylinder(pos+Vector3.UP*1.0,2.0,0.06,Color("#303b46"))
	cube(pos+Vector3.UP*2.03,Vector3(0.32,0.08,0.32),Color("#f6c96b"))

func build_world():
	cube(Vector3(0,-0.2,0),Vector3(34,0.4,34),Color("#59745d"))
	for x in range(-14,15,4):
		cube(Vector3(x,0.015,0),Vector3(0.1,0.03,32),Color("#c9b483"))
	for z in range(-14,15,4):
		cube(Vector3(0,0.02,z),Vector3(32,0.03,0.1),Color("#c9b483"))
	# Layered architecture gives the new third-person slice a readable town silhouette.
	building(Vector3(-7,0,-5),Vector3(5,2.8,5),Color("#506a75"),Color("#263d4a"))
	building(Vector3(7,0,0),Vector3(5,3.2,5),Color("#765e50"),Color("#493a36"))
	building(Vector3(-4,0,8),Vector3(5,2.7,5),Color("#5d765c"),Color("#334b3d"))
	building(Vector3(7,0,8),Vector3(4,2.6,4),Color("#777a7c"),Color("#3f5058"))
	for pos in [Vector3(-13,0,-12),Vector3(-13,0,11),Vector3(13,0,-11),Vector3(13,0,12),Vector3(-2,0,-12),Vector3(3,0,12)]: tree(pos)
	for pos in [Vector3(-3,0,-3),Vector3(3,0,-3),Vector3(-3,0,3),Vector3(4,0,5),Vector3(-11,0,0),Vector3(11,0,4)]: street_lamp(pos)
	# Factory stacks and tanks form the industrial skyline.
	for x in [-8.0,-6.7,-5.4]: cylinder(Vector3(x,2.9,-5),3.4,0.22,Color("#9c5b46"))
	for x in [5.2,6.2,7.2]: cylinder(Vector3(x,2.1,3.0),2.0,0.35,Color("#9aa5a5"))
	for x in [-10,-8,-6]:
		cube(Vector3(x,0.2,8),Vector3(0.12,0.28,4.2),Color("#68a45d"))
		sphere(Vector3(x,0.42,8),0.16,Color("#e6ad63"))
	# Greenhouse frames and glass-like roof strips.
	for x in [8.0,10.0,12.0]:
		for z in [7.0,11.0]: cube(Vector3(x,1.1,z),Vector3(0.09,2.2,0.09),Color("#c5d7d1"))
	for z in [7.0,11.0]: cube(Vector3(10,2.2,z),Vector3(4.2,0.08,0.08),Color("#d8e8df"))
	for data in [[Vector3(-7,1,-5),Vector3(5,2,5),Color("#4c6670")],[Vector3(7,1,0),Vector3(5,2,5),Color("#6c5648")],[Vector3(-4,1,8),Vector3(5,2,5),Color("#556b54")],[Vector3(7,0.8,8),Vector3(4,1.6,4),Color("#6d6f72")]]:
		cube(data[0],data[1],data[2])
	# Greenhouse and farm plots are part of the first playable town slice.
	cube(Vector3(-8,0.06,8),Vector3(6,0.1,5),Color("#6e513a"))
	for x in [-10,-8,-6]: cube(Vector3(x,0.14,8),Vector3(0.12,0.12,4.5),Color("#66a45c"))
	for x in [-10,-8,-6]: cube(Vector3(x,0.18,8),Vector3(0.3,0.08,0.3),Color("#e2a85f"))
	for z in [-1.5,1.5]: cube(Vector3(10,1.4,z),Vector3(5,2.8,0.1),Color("#77b8bd"))
	var sun=DirectionalLight3D.new(); sun.rotation_degrees=Vector3(-50,-30,0); sun.light_energy=1.1; sun.shadow_enabled=true; add_child(sun)
	var environment=WorldEnvironment.new(); environment.environment=Environment.new(); environment.environment.background_mode=Environment.BG_COLOR; environment.environment.background_color=Color("#8db7c7"); environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; environment.environment.ambient_light_color=Color.WHITE; environment.environment.ambient_light_energy=0.7; add_child(environment)
	build_player()

func build_player():
	# The player stays below the height of the smallest town building.
	var body=MeshInstance3D.new(); var capsule=CapsuleMesh.new(); capsule.radius=0.24; capsule.height=1.0; capsule.radial_segments=10; body.mesh=capsule; body.position=Vector3(0,0.62,0); body.material_override=mat(Color("#4e79a1")); player.add_child(body)
	var head=MeshInstance3D.new(); var sphere=SphereMesh.new(); sphere.radius=0.22; sphere.height=0.44; sphere.radial_segments=10; head.mesh=sphere; head.position=Vector3(0,1.28,0); head.material_override=mat(Color("#d59a73")); player.add_child(head)
	var pack=MeshInstance3D.new(); var pack_mesh=BoxMesh.new(); pack_mesh.size=Vector3(0.36,0.46,0.16); pack.mesh=pack_mesh; pack.position=Vector3(0,0.78,0.18); pack.material_override=mat(Color("#8b633d")); player.add_child(pack)
	var weapon=MeshInstance3D.new(); var weapon_mesh=BoxMesh.new(); weapon_mesh.size=Vector3(0.07,0.95,0.07); weapon.mesh=weapon_mesh; weapon.position=Vector3(0.32,0.78,0.1); weapon.rotation.z=-0.25; weapon.material_override=mat(Color("#d4dde1"),true); player.add_child(weapon)
	add_child(player)

func _physics_process(delta):
	if screen!=Screen.GAME or not movement_enabled: return
	var input=Input.get_vector("move_left","move_right","move_forward","move_back")
	if touch_move.length_squared()>0.0:
		input=touch_move
	var direction=Vector3(input.x,0,input.y)
	player.velocity=direction.normalized()*4.0 if direction.length_squared()>0.0 else Vector3.ZERO
	player.move_and_slide()
	player.position.x=clamp(player.position.x,-15.0,15.0)
	player.position.z=clamp(player.position.z,-15.0,15.0)
	if direction.length_squared()>0.0:
		player.look_at(player.position+direction,Vector3.UP)
	camera.position=camera.position.lerp(player.position+Vector3(0,2.8,5.2),1.0-exp(-8.0*delta))
	camera.look_at(player.position+Vector3.UP*0.78)
