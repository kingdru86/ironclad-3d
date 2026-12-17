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
const AccountSecurityViewType = preload("res://scripts/account_security_view.gd")
const PlayerControllerType = preload("res://scripts/player_controller.gd")
const ThirdPersonCameraType = preload("res://scripts/third_person_camera.gd")
const WorldConfigType = preload("res://scripts/world_config.gd")
const CLIENT_VERSION := "0.1.0"

enum Screen { TITLE, LOGIN, HOME, GAME_SELECT, SERVER, CHARACTER, GAME }

var appearance = preload("res://scripts/appearance_service.gd").new()
var screen := Screen.TITLE
var ui := CanvasLayer.new()
var content:VBoxContainer
var player := PlayerControllerType.new()
var camera_rig := ThirdPersonCameraType.new()
var world_root := Node3D.new()
var status:Label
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
var login_notice := ""
var pending_profile_message:Label
var viewing_player := ""
const PRIVACY_CHOICES := [["public","Public"],["friends","Friends only"],["private","Only me"]]

func _ready():
	event_bus=EventBusType.new()
	module_manager=ModuleManagerType.new(event_bus)
	update_service=UpdateServiceType.new()
	add_child(update_service)
	remote_auth=RemoteAuthServiceType.new(); add_child(remote_auth); remote_auth.completed.connect(_remote_auth_completed)
	remote_auth.load_server_modules()
	remote_auth.restore_session()
	update_service.mandatory_update.connect(_show_required_update)
	register_core_modules()
	register_manifests()
	add_child(world_root)
	build_world()
	player.use_input_actions = true
	player.bounds = Rect2(-15.0,-15.0,30.0,30.0)
	player.respawn_position = Vector3(0,0.1,4)
	camera_rig.target = player
	add_child(camera_rig)
	camera_rig.reset_view()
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
	var succeeded=bool(result.get("ok",false))
	match path:
		"/v1/modules":
			# Client modules that need a server module the server lacks are switched off.
			if succeeded: module_manager.apply_server_report(result)
			else: module_manager.clear_server_report()
			return
		"/v1/auth/register":
			if pending_auth_mode!="register": return
			show_auth_message(result,"Account creation failed.")
			if not succeeded: return
			auth.account=remote_auth.account
			auth.session_token=remote_auth.session_token
			pending_auth_message=null
			pending_auth_mode=""
			show_recovery_codes(result.get("recovery_codes",[]))
			return
		"/v1/auth/recover":
			if not succeeded:
				show_auth_message(result,"Recovery failed.")
				return
			login_notice="Password changed. Sign in with your new password. You have %d recovery codes left." % int(result.get("recovery_codes_remaining",0))
			pending_auth_message=null
			show_login()
			return
		"/v1/auth/login", "/v1/auth/session":
			show_auth_message(result,"Authentication failed.")
			if not succeeded: return
			auth.account=remote_auth.account
			auth.session_token=remote_auth.session_token
			pending_auth_message=null
			show_home()
			remote_auth.load_profile()
			remote_auth.list_friends()
			remote_auth.list_characters()
			return
	# Other account calls (password, devices, recovery codes) are handled by the security screen.
	if path.begins_with("/v1/auth/"): return
	if path=="/v1/profile":
		finish_profile_save(result)
		return
	if path.begins_with("/v1/profile?"):
		store_player_profile(result)
		return
	if not result.get("ok",false): return
	if result.has("friends"):
		social.friends=[]; social.profiles.clear()
		for friend in result.friends:
			var name=str(friend.get("username","")); if name.is_empty(): continue
			social.friends.append(name); social.profiles[name]=friend; social.presence[name]={"state":"online" if friend.get("online",false) else "offline","game":""}
	if result.has("requests"):
		social.friend_requests=[]
		for request in result.requests: social.receive_friend_request(str(request.get("username",request)))
	if result.has("friends") and screen==Screen.HOME: show_home()

func finish_profile_save(result:Dictionary):
	if result.get("ok",false) and result.has("profile"):
		social.profile=result.profile
	if is_instance_valid(pending_profile_message):
		pending_profile_message.text="Profile saved." if result.get("ok",false) else str(result.get("message","Could not save your profile."))

## Someone else's profile, as the server lets this player see it.
func store_player_profile(result:Dictionary):
	if not result.get("ok",false):
		if int(result.get("status",0))==403 and viewing_player!="":
			social.profiles[viewing_player]={"username":viewing_player,"user_id":"","bio":str(result.get("message","")),"restricted":true}
			render_player_profile(viewing_player)
		return
	if not result.has("profile"):
		return
	var profile:Dictionary=result.profile
	var name=str(profile.get("username",""))
	social.profiles[name]=profile
	if screen==Screen.HOME and viewing_player==name:
		render_player_profile(name)

func show_auth_message(result:Dictionary, fallback:String):
	if pending_auth_message!=null:
		pending_auth_message.text=str(result.get("message",fallback))

func _show_required_update(version:String, _apk_url:String):
	clear_ui()
	var root=CenterContainer.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.add_child(root)
	var panel=PanelContainer.new(); panel.custom_minimum_size=Vector2(520,300); panel.add_theme_stylebox_override("panel",panel_style(appearance.color_for("#0d2437ee"),appearance.color_for("#d9a957"))); root.add_child(panel)
	content=VBoxContainer.new(); content.alignment=BoxContainer.ALIGNMENT_CENTER; content.add_theme_constant_override("separation",14); panel.add_child(content)
	add_title("UPDATE REQUIRED",28,appearance.color_for("#ffe2a0")); add_title("Version %s is required to continue playing." % version,15,appearance.color_for("#c6d5dc")); add_title("Approve the Android installer, then reopen Ironclad.",13,appearance.color_for("#75e5d5")); add_button("UPDATE NOW",update_service.open_apk_update); add_button("CHECK AGAIN",update_service.check_for_updates)

func register_core_modules():
	registry.register_plugin("core-ui", "0.1.0", ["ui_theme", "screen_flow"], self)
	registry.register_plugin("core-world", "0.2.0", ["world_generator", "navigation", "player_controller", "third_person_camera"], self)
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
		ui.remove_child(child)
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
	var notice_text:=login_notice; login_notice=""
	var server_url=add_field("Server URL (PC LAN address)",false,remote_auth.api_url,38)
	var user=add_field("Username",false,auth.get_remembered_username(),42)
	var passcode=add_field("Password",true,"",42)
	var login_options=HBoxContainer.new(); login_options.add_theme_constant_override("separation",12); content.add_child(login_options)
	var remember_username=CheckBox.new(); remember_username.text="Remember username"; remember_username.button_pressed=not auth.get_remembered_username().is_empty(); login_options.add_child(remember_username)
	var remember_device=CheckBox.new(); remember_device.text="Remember this device"; remember_device.button_pressed=remote_auth.remember_device; login_options.add_child(remember_device)
	var message=Label.new(); message.text=notice_text; message.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; message.add_theme_color_override("font_color",appearance.color_for("#ffcf88")); content.add_child(message)
	var sign_in=Button.new()
	sign_in.text="SIGN IN"
	sign_in.custom_minimum_size.y=44
	sign_in.pressed.connect(attempt_login.bind(server_url,user,passcode,remember_username,remember_device,message))
	content.add_child(sign_in)
	var quick_unlock=Button.new(); quick_unlock.text="USE BIOMETRIC / DEVICE UNLOCK"; quick_unlock.custom_minimum_size.y=42; quick_unlock.disabled=remote_auth.session_token.is_empty(); quick_unlock.pressed.connect(func(): device_unlock(message)); content.add_child(quick_unlock)
	var unlock_hint=Label.new(); unlock_hint.text="Passwords are never stored. Device unlock resumes your saved server session; native biometrics need a plugin that is not in this build."; unlock_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; unlock_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; unlock_hint.add_theme_font_size_override("font_size",11); unlock_hint.add_theme_color_override("font_color",appearance.color_for("#9eb6c0")); content.add_child(unlock_hint)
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
	var user=add_field("Username",false,"",42)
	var passcode=add_field("Password (8+ characters)",true,"",42)
	var confirm=add_field("Confirm password",true,"",42)
	var message=Label.new(); message.text="Username: 3-24 letters, numbers or underscores • Password: 8+ characters"; message.custom_minimum_size.y=34; message.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; message.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; message.add_theme_font_size_override("font_size",12); message.add_theme_color_override("font_color",appearance.color_for("#ffcf88")); content.add_child(message)
	var create=Button.new(); create.text="CREATE ACCOUNT"; create.custom_minimum_size.y=52; create.focus_mode=Control.FOCUS_ALL; create.pressed.connect(func(): attempt_register(user,passcode,confirm,message)); content.add_child(create)
	add_button("BACK TO SIGN IN",show_login)

func attempt_register(user:LineEdit, passcode:LineEdit, confirm:LineEdit, message:Label):
	if user.text.strip_edges().length()<3:
		message.text="Username must be at least 3 characters."
		return
	if passcode.text.length()<8:
		message.text="Password must be at least 8 characters."
		return
	if passcode.text!=confirm.text:
		message.text="Passwords do not match."
		return
	pending_auth_mode="register"
	pending_auth_message=message
	message.text="Creating account on server…"
	remote_auth.request_register(user.text,passcode.text)

func attempt_login(server_url:LineEdit, user:LineEdit, passcode:LineEdit, remember_username:CheckBox, remember_device:CheckBox, message:Label):
	remote_auth.api_url=server_url.text.strip_edges().rstrip("/")
	remote_auth.remember_device=remember_device.button_pressed
	auth.remember(user.text if remember_username.button_pressed else "",remember_device.button_pressed)
	pending_auth_mode="login"
	pending_auth_message=message
	message.text="Connecting to account server…"
	if remote_auth.is_insecure_transport():
		message.text="Warning: this server uses plain HTTP over the internet, so your password can be intercepted. Ask the host to enable HTTPS.\n"+message.text
	remote_auth.request_login(user.text,passcode.text)

## Centered account card used by the recovery screens. Sets `content` to its column.
func begin_card(card_size:Vector2):
	clear_ui()
	var root=CenterContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)
	var panel=PanelContainer.new()
	panel.custom_minimum_size=card_size
	panel.add_theme_stylebox_override("panel",panel_style(appearance.color_for("#0d2437ee"),appearance.color_for("#d9a957")))
	root.add_child(panel)
	content=VBoxContainer.new()
	content.add_theme_constant_override("separation",12)
	panel.add_child(content)

func add_message_label() -> Label:
	var label=Label.new()
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color",appearance.color_for("#ffcf88"))
	content.add_child(label)
	return label

func show_reset_password():
	begin_card(Vector2(480,500))
	add_title("RECOVER ACCOUNT",25,appearance.color_for("#ffe2a0"))
	add_title("Use one of the recovery codes you saved when you registered. Each code works once.",14,appearance.color_for("#c6d5dc"))
	var server_url=add_field("Server URL",false,remote_auth.api_url,38)
	var user=add_field("Username",false,auth.get_remembered_username())
	var code=add_field("Recovery code (XXXX-XXXX-XXXX-XXXX)")
	var fresh=add_field("New password (8+ characters)",true)
	var confirm=add_field("Confirm new password",true)
	var message=add_message_label()
	var reset=Button.new()
	reset.text="RESET PASSWORD"
	reset.custom_minimum_size.y=44
	reset.pressed.connect(attempt_recovery.bind(server_url,user,code,fresh,confirm,message))
	content.add_child(reset)
	add_button("BACK TO SIGN IN",show_login)

func attempt_recovery(server_url:LineEdit, user:LineEdit, code:LineEdit, fresh:LineEdit, confirm:LineEdit, message:Label):
	if fresh.text.length()<8:
		message.text="New password must be at least 8 characters."
		return
	if fresh.text!=confirm.text:
		message.text="Passwords do not match."
		return
	remote_auth.api_url=server_url.text.strip_edges().rstrip("/")
	pending_auth_message=message
	message.text="Checking recovery code…"
	remote_auth.request_recover(user.text,code.text,fresh.text)

func show_recovery_codes(codes:Array):
	screen=Screen.HOME
	begin_card(Vector2(480,460))
	add_title("SAVE YOUR RECOVERY CODES",23,appearance.color_for("#ffe2a0"))
	add_title("These are the only way back into your account if you forget your password. They are shown once. Each works one time.",14,appearance.color_for("#c6d5dc"))
	var list=Label.new()
	list.text="\n".join(codes)
	list.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	list.add_theme_font_size_override("font_size",19)
	list.add_theme_color_override("font_color",Color("#f2f5f3"))
	content.add_child(list)
	add_button("COPY ALL CODES",func(): DisplayServer.clipboard_set("\n".join(codes)))
	var saved=CheckBox.new()
	saved.text="I have saved these codes somewhere safe"
	content.add_child(saved)
	var continue_button=Button.new()
	continue_button.text="CONTINUE"
	continue_button.custom_minimum_size.y=46
	continue_button.disabled=true
	content.add_child(continue_button)
	saved.toggled.connect(func(checked): continue_button.disabled=not checked)
	continue_button.pressed.connect(finish_registration)

func finish_registration():
	show_home()
	remote_auth.load_profile()
	remote_auth.list_friends()
	remote_auth.list_characters()

func show_security():
	var center=social_page("SECURITY")
	content=center
	content.add_theme_constant_override("separation",10)
	var view=AccountSecurityViewType.new()
	view.transport=remote_auth
	view.accent=appearance.accent()
	view.muted=appearance.color_for("#c6d5dc")
	view.warning=appearance.color_for("#ffcf88")
	content.add_child(view)
	add_button("BACK TO SETTINGS",show_settings)

## Resumes the saved SERVER session. A local file alone never signs anyone in.
func device_unlock(message:Label):
	if remote_auth.session_token.is_empty():
		message.text="No saved session on this device. Sign in with your password."
		return
	if auth.biometric_available():
		var verified=auth.biometric_login()
		if not verified.ok and verified.message.contains("not completed"):
			message.text=verified.message
			return
	pending_auth_message=message
	message.text="Resuming your saved session…"
	remote_auth.restore_session()

func dashboard_context(section:String="HOME") -> Dictionary:
	var config=module_manager.get_config("community-dashboard")
	return {"appearance":appearance,"social":social,"account":auth.account,"transport":remote_auth,
		"ui_factory":module_manager.build_ui,
		"compact":get_window().size.x<760,
		"section":section,"brand":str(ProjectSettings.get_setting("ironclad/brand_name",config.get("brand","IRONCLAD"))),
		"game_label":config.get("game_label","New World"),
		"content_ready":func(_center): pass,"open_profile":show_player_profile,
		"navigation":{"HOME":show_home,"PROFILE":show_profile,"FRIENDS":show_friends,"MESSAGES":show_messages,
			"GAMES":show_game_selection,"SETTINGS":show_settings,"LOGOUT":sign_out,
			"GROUPS":func(): show_social_section("GROUPS","Groups and community features are in development."),
			"EVENTS":func(): show_social_section("EVENTS","Community events are in development."),
			"COLLECTIONS":func(): show_social_section("COLLECTIONS","Your game collection will appear here."),
			"SEARCH":show_friends,"NOTIFICATIONS":func(): show_social_section("NOTIFICATIONS","No new notifications.")}}

func show_home():
	screen=Screen.HOME; social.set_presence("online")
	var center=social_page("HOME")
	var activity=module_manager.build_ui("social.activity",dashboard_context())
	if activity!=null: center.add_child(activity)
	else:
		add_title("Welcome",24,appearance.color_for("#f2f5f3")); add_button("GAMES",show_game_selection)

func social_page(title:String) -> VBoxContainer:
	clear_ui()
	var shell=module_manager.build_ui("social.shell",dashboard_context(title))
	if shell!=null:
		ui.add_child(shell); content=shell.center; return content
	# Independently playable baseline when optional dashboard modules are absent.
	var root=CenterContainer.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ui.add_child(root)
	content=VBoxContainer.new(); content.custom_minimum_size=Vector2(420,300); root.add_child(content)
	add_title(title,26,appearance.color_for("#f2f5f3"))
	add_button("HOME",show_home); add_button("GAMES",show_game_selection); add_button("LOG OUT",sign_out)
	return content

func show_social_section(title:String, description:String):
	var center=social_page(title); content=center; add_title(title,26,appearance.color_for("#ffe2a0")); add_title(description,15,appearance.color_for("#c6d5dc")); add_spacer(12); add_button("BACK TO COMMUNITY",show_home)

func sign_out():
	social.set_presence("offline")
	remote_auth.logout()
	auth.logout()
	show_title()

func show_profile():
	viewing_player=""
	var center=social_page("PROFILE")
	content=center
	content.add_theme_constant_override("separation",12)
	add_title("PROFILE",28,appearance.color_for("#ffe2a0"))
	add_title(str(auth.account.get("username","Survivor-01")),22,appearance.color_for("#f2f5f3"))
	add_title("User ID  "+auth.format_user_id(auth.get_user_id()),15,appearance.color_for("#75e5d5"))
	add_caption("Display name (optional)")
	var display_name=add_field("Display name",false,str(social.profile.get("display_name","")))
	add_caption("Status")
	var status_edit=add_field("Status",false,str(social.profile.get("status","Online")))
	var media_editor=module_manager.build_ui("profile.media-editor",dashboard_context("PROFILE"))
	if media_editor!=null: content.add_child(media_editor)
	var avatar_picker=module_manager.build_ui("profile.avatar-picker",dashboard_context("PROFILE"))
	if avatar_picker!=null: content.add_child(avatar_picker)
	add_caption("About you")
	var bio=TextEdit.new()
	bio.placeholder_text="Tell the community about yourself"
	bio.text=str(social.profile.get("bio",""))
	bio.custom_minimum_size.y=120
	content.add_child(bio)
	add_caption("Who can see your profile")
	var privacy=OptionButton.new()
	for choice in PRIVACY_CHOICES: privacy.add_item(choice[1])
	for index in PRIVACY_CHOICES.size():
		if PRIVACY_CHOICES[index][0]==str(social.profile.get("privacy","public")): privacy.selected=index
	content.add_child(privacy)
	var message=Label.new()
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_color_override("font_color",appearance.color_for("#ffcf88"))
	content.add_child(message)
	pending_profile_message=message
	var save=Button.new()
	save.text="SAVE PROFILE"
	save.pressed.connect(save_profile.bind(display_name,status_edit,bio,privacy,message))
	content.add_child(save)
	add_button("BACK TO COMMUNITY",show_home)

func save_profile(display_name:LineEdit, status_edit:LineEdit, bio:TextEdit, privacy:OptionButton, message:Label):
	if remote_auth.session_token=="":
		message.text="Sign in to save your profile."
		return
	message.text="Saving…"
	remote_auth.update_profile({
		"display_name":display_name.text,
		"status":status_edit.text,
		"bio":bio.text,
		"privacy":PRIVACY_CHOICES[privacy.selected][0],
	})

func show_player_profile(player_id:String):
	if player_id=="You" or player_id==auth.account.get("username",""):
		show_profile()
		return
	viewing_player=player_id
	if remote_auth.session_token!="":
		remote_auth.load_public_profile(player_id)
	render_player_profile(player_id)

## Draws what is known about a player. Called again when the server's answer arrives.
func render_player_profile(player_id:String):
	var profile=social.get_profile(player_id)
	var center=social_page("PLAYER PROFILE")
	content=center
	content.add_theme_constant_override("separation",12)
	var context=dashboard_context("PROFILE")
	context["media_username"]=player_id
	var pictures=module_manager.build_ui("profile.media-view",context)
	if pictures!=null: content.add_child(pictures)
	var shown_name=str(profile.get("display_name","")) if str(profile.get("display_name",""))!="" else str(profile.username)
	add_title("PLAYER PROFILE",26,appearance.color_for("#ffe2a0"))
	add_title(shown_name,23,appearance.color_for("#f2f5f3"))
	add_title("@"+str(profile.username),14,appearance.color_for("#c6d5dc"))
	add_title("ID  "+str(profile.user_id),16,appearance.color_for("#ffe2a0"))
	add_title(social.presence_text(player_id),15,appearance.color_for("#75e5d5"))
	var about="This profile is hidden by its owner." if profile.get("restricted",false) else str(profile.bio)
	add_title(about,14,appearance.color_for("#c6d5dc"))
	var message=Label.new()
	message.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	message.add_theme_color_override("font_color",appearance.color_for("#ffcf88"))
	content.add_child(message)
	var request=Button.new()
	request.text="SEND FRIEND REQUEST"
	request.disabled=player_id in social.friends
	request.pressed.connect(send_friend_request.bind(player_id,message))
	content.add_child(request)
	add_button("BACK TO COMMUNITY",show_home)

func send_friend_request(player_id:String, message:Label):
	var local_result=social.send_friend_request(player_id)
	message.text=local_result.message
	if local_result.ok and remote_auth.session_token!="":
		remote_auth.send_friend_request(player_id)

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
	add_button("ACCOUNT & SECURITY",show_security)
	add_title("Client updates",18,appearance.accent())
	add_title("Header artwork",18,appearance.color_for("#f2f5f3"))
	var header_picker=OptionButton.new(); header_picker.add_item("Follow interface theme"); header_picker.set_item_metadata(0,"theme")
	for entry in appearance.THEMES:
		if entry[0] in ["system","dark","light"]: continue
		header_picker.add_item(entry[1]); header_picker.set_item_metadata(header_picker.item_count-1,entry[0])
		if appearance.selected_header==entry[0]: header_picker.select(header_picker.item_count-1)
	header_picker.item_selected.connect(func(index): appearance.select_header(str(header_picker.get_item_metadata(index))); show_settings()); content.add_child(header_picker)
	var activity_preferences=module_manager.build_ui("social.preferences",dashboard_context("SETTINGS"))
	if activity_preferences!=null: content.add_child(activity_preferences)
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
	player.teleport(player.respawn_position)
	movement_enabled=true
	camera_rig.reset_view()
	# The full-screen HUD root must not swallow mouse input, or orbit/zoom never reach the camera.
	var hud=Control.new(); hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); hud.mouse_filter=Control.MOUSE_FILTER_IGNORE; ui.add_child(hud)
	var plate=PanelContainer.new(); plate.position=Vector2(20,20); plate.custom_minimum_size=Vector2(250,86); plate.add_theme_stylebox_override("panel",panel_style(Color("#0d2437e8"),appearance.color_for("#d9a957"))); hud.add_child(plate)
	var label=Label.new(); label.text="Survivor-01\nLEVEL 1  "+selected_class+"\nHP 100 / 100"; label.add_theme_font_size_override("font_size",17); plate.add_child(label)
	var hp_orb=preload("res://scripts/orb.gd").new(); hp_orb.title="HP"; hp_orb.tint=Color("#d84b55"); hp_orb.position=Vector2(112,645); hp_orb.z_index=4; hud.add_child(hp_orb)
	var mp_orb=preload("res://scripts/orb.gd").new(); mp_orb.title="MP"; mp_orb.tint=Color("#4a90e2"); mp_orb.position=Vector2(180,645); mp_orb.z_index=4; hud.add_child(mp_orb)
	var help=Label.new(); help.text="WASD Move  •  Shift Sprint  •  Space Jump\nRight-drag Orbit  •  Wheel Zoom"; help.position=Vector2(20,152); help.add_theme_color_override("font_color",appearance.color_for("#ffe2a0")); help.add_theme_color_override("font_outline_color",Color("#0d2437")); help.add_theme_constant_override("outline_size",5); hud.add_child(help)
	build_touch_controls(hud)
	status=Label.new(); status.text="Foundry City  •  Safe settlement  •  World: Eternal"; status.position=Vector2(20,115); status.add_theme_color_override("font_color",appearance.color_for("#c6d5dc")); hud.add_child(status)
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
	pad.position=Vector2(320,516)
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
	add_jump_button(parent)

func add_jump_button(parent:Control):
	var button=Button.new(); button.text="JUMP"; button.position=Vector2(480,532); button.custom_minimum_size=Vector2(64,56); button.add_theme_font_size_override("font_size",11)
	button.add_theme_stylebox_override("normal",control_style(Color("#17374a"),Color("#c99342"),10,2))
	button.pressed.connect(func(): player.request_jump())
	parent.add_child(button)

func add_move_button(parent:Container, caption:String, direction:Vector2):
	var button=Button.new(); button.text=caption; button.custom_minimum_size=Vector2(42,32); button.add_theme_font_size_override("font_size",15); button.add_theme_stylebox_override("normal",control_style(Color("#17374a"),Color("#c99342"),6,1)); button.add_theme_stylebox_override("pressed",control_style(appearance.color_for("#28576b"),appearance.color_for("#ffe19a"),6,2))
	button.button_down.connect(func(): touch_move=direction)
	button.button_up.connect(func(): if touch_move==direction: touch_move=Vector2.ZERO)
	parent.add_child(button)

func add_title(text:String, size:int, color:Color):
	var label=Label.new(); label.text=text; label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER; label.add_theme_font_size_override("font_size",size); label.add_theme_color_override("font_color",color); content.add_child(label)

func add_button(text:String, callback:Callable):
	var button=Button.new(); button.text=text; button.custom_minimum_size.y=46; button.pressed.connect(callback); content.add_child(button)

func add_field(placeholder:String, secret:=false, text:="", height:=42) -> LineEdit:
	var field=LineEdit.new(); field.placeholder_text=placeholder; field.secret=secret; field.text=text; field.custom_minimum_size.y=height; content.add_child(field); return field

func add_caption(text:String):
	var label=Label.new()
	label.text=text
	label.add_theme_font_size_override("font_size",13)
	label.add_theme_color_override("font_color",appearance.color_for("#c6d5dc"))
	content.add_child(label)

func add_spacer(amount:int):
	var spacer=Control.new(); spacer.custom_minimum_size.y=amount; content.add_child(spacer)

func mat(color:Color, emission:=false):
	var material=StandardMaterial3D.new(); material.albedo_color=color; material.roughness=0.8
	if emission: material.emission_enabled=true; material.emission=color; material.emission_energy_multiplier=0.4
	return material

func solid_cube(pos:Vector3, size:Vector3, color:Color):
	# Visible box that also blocks the player and the camera arm (world physics layer).
	cube(pos,size,color)
	var body=StaticBody3D.new(); body.position=pos; body.collision_layer=WorldConfigType.PHYSICS_LAYER_WORLD; body.collision_mask=0
	var shape=BoxShape3D.new(); shape.size=size
	var collider=CollisionShape3D.new(); collider.shape=shape; body.add_child(collider); world_root.add_child(body)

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
	solid_cube(pos+Vector3.UP*size.y*0.5,size,wall)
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
	solid_cube(Vector3(0,-0.2,0),Vector3(34,0.4,34),Color("#59745d"))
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
	# Collision, model and movement live in the core PlayerController contract.
	add_child(player)

func _physics_process(_delta):
	var playing = screen==Screen.GAME and movement_enabled
	camera_rig.enabled=playing
	player.enabled=playing
	if not playing: return
	player.camera_yaw=camera_rig.yaw
	player.touch_move=touch_move
