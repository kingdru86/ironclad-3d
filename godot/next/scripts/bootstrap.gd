extends Node3D
## The application: boots the core, loads modules, and moves between the title, sign-in,
## character and game screens.

const PluginRegistryType = preload("res://scripts/plugin_registry.gd")
const ServerSessionType = preload("res://scripts/server_session.gd")
const SocialServiceType = preload("res://scripts/social_service.gd")
const CharacterServiceType = preload("res://scripts/character_service.gd")
const AuthServiceType = preload("res://scripts/auth_service.gd")
const EventBusType = preload("res://scripts/event_bus.gd")
const ModuleManagerType = preload("res://scripts/module_manager.gd")
const PresenceProvider = preload("res://modules/presence/provider.gd")
const MessengerProvider = preload("res://modules/messenger/provider.gd")
const MessengerDesktop = preload("res://modules/messenger/messenger_desktop.gd")
const UpdateServiceType = preload("res://scripts/update_service.gd")
const LocalWorldType = preload("res://scripts/local_world.gd")
const RemoteAuthServiceType = preload("res://scripts/remote_auth_service.gd")
const AccountSecurityViewType = preload("res://scripts/account_security_view.gd")
const PlayerControllerType = preload("res://scripts/player_controller.gd")
const ThirdPersonCameraType = preload("res://scripts/third_person_camera.gd")
const WorldConfigType = preload("res://scripts/world_config.gd")
const CLIENT_VERSION := "0.3.3"

const ScreenIds = preload("res://scripts/screens/screen_ids.gd")
const Screen = ScreenIds.Screen
const UiKitType = preload("res://scripts/screens/ui_kit.gd")
const WorldBuilderType = preload("res://scripts/screens/world_builder.gd")
const AuthScreensType = preload("res://scripts/screens/auth_screens.gd")
const SocialScreensType = preload("res://scripts/screens/social_screens.gd")
const GameScreensType = preload("res://scripts/screens/game_screens.gd")
const CharacterScreensType = preload("res://scripts/screens/character_screens.gd")
const GameStyleType = preload("res://scripts/screens/game_style.gd")

var appearance = preload("res://scripts/appearance_service.gd").new()
var screen := Screen.TITLE
var ui := CanvasLayer.new()
var content:VBoxContainer
var player := PlayerControllerType.new()
var camera_rig := ThirdPersonCameraType.new()
var world_root := Node3D.new()
var status:Label
var selected_class := "Warrior"
## The character picked on character select; the world joins as this character.
var selected_character := ""
var selected_server := "Eternal"
var feed_visibility := "friends"
var friends_page_open := false  ## the friends screen is showing and should refresh with new data
var friends_notice := ""
var messenger_desktop  ## the floating messenger: launcher, buddy list and chat windows
var chat_peer := ""  ## the player whose chat is showing ("" when none)
var chat_notice := ""
var chat_list: VBoxContainer  ## where the open chat's messages are drawn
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
var local_world
## The eight numbered hotbar buttons of the current game screen (rebuilt with it).
var hotbar_slots: Array = []
## Where the action bar is on screen (set with it), for modules that line up with it.
var hotbar_rect := Rect2()
## "login" or "register" while Single Player is signing in to its own world, else "".
var solo_step := ""
var remote_auth
var pending_auth_message:Label
var pending_auth_mode := ""
var login_notice := ""
var pending_profile_message:Label
var viewing_player := ""
## Screen scripts. Each owns one area of the interface and shares this node's state.
var ui_kit = UiKitType.new(self)
var world_builder = WorldBuilderType.new(self)
var auth_screens = AuthScreensType.new(self)
var social_screens = SocialScreensType.new(self)
var game_screens = GameScreensType.new(self)
var character_screens = CharacterScreensType.new(self)
## The in-game UI look; a UI theme module can dress it through the "game.style" UI slot.
var game_style = GameStyleType.new()
const PRIVACY_CHOICES := [["public", "Public"], ["friends", "Friends only"], ["private", "Only me"]]


func _ready():
	event_bus = EventBusType.new()
	module_manager = ModuleManagerType.new(event_bus)
	game_style = GameStyleType.new(module_manager)
	update_service = UpdateServiceType.new()
	add_child(update_service)
	local_world = LocalWorldType.new()
	add_child(local_world)
	remote_auth = RemoteAuthServiceType.new()
	add_child(remote_auth)
	remote_auth.completed.connect(_remote_auth_completed)
	messenger_desktop = MessengerDesktop.new()
	add_child(messenger_desktop)
	messenger_desktop.setup(self)
	# Headless simulations must not join a remembered live account.
	if DisplayServer.get_name() == "headless":
		remote_auth.session_token = ""
	else:
		remote_auth.load_server_modules()
		remote_auth.restore_session()
	update_service.mandatory_update.connect(_show_required_update)
	register_core_modules()
	register_manifests()
	add_child(world_root)
	player.use_input_actions = true
	player.bounds = Rect2(-15.0, -15.0, 30.0, 30.0)
	player.respawn_position = Vector3(0, 0.1, 4)
	build_world()
	camera_rig.target = player
	add_child(camera_rig)
	camera_rig.reset_view()
	add_child(ui)
	show_title()
	call_deferred("_check_updates_on_start")


## Runs once the first frame is set up: tells the updater this launch worked (so an
## installed content pack is kept), then checks for a newer one unless running headless.
func _check_updates_on_start():
	update_service.confirm_launch()
	update_service.server_url = remote_auth.api_url
	# Network failure is non-blocking; the client remains playable offline.
	if DisplayServer.get_name() == "headless":
		return
	update_service.check_for_updates()


func _remote_auth_completed(result: Dictionary):
	update_service.server_url = remote_auth.api_url
	var path = str(result.get("path", ""))
	var succeeded = bool(result.get("ok", false))
	if solo_step != "" and path in ["/v1/auth/login", "/v1/auth/register"]:
		_solo_auth_completed(path, succeeded, result)
		return
	_forward_reply(result)
	match path:
		"/v1/modules":
			# Client modules that need a server module the server lacks are switched off.
			if succeeded:
				module_manager.apply_server_report(result)
			else:
				module_manager.clear_server_report()
			return
		"/v1/auth/register":
			if pending_auth_mode != "register":
				return
			show_auth_message(result, "Account creation failed.")
			if not succeeded:
				return
			auth.account = remote_auth.account
			auth.session_token = remote_auth.session_token
			pending_auth_message = null
			pending_auth_mode = ""
			show_recovery_codes(result.get("recovery_codes", []))
			return
		"/v1/auth/recover":
			if not succeeded:
				show_auth_message(result, "Recovery failed.")
				return
			login_notice = "Password changed. Sign in with your new password. You have %d recovery codes left." % int(result.get("recovery_codes_remaining", 0))
			pending_auth_message = null
			show_login()
			return
		"/v1/auth/login", "/v1/auth/session":
			show_auth_message(result, "Authentication failed.")
			if not succeeded:
				return
			auth.account = remote_auth.account
			auth.session_token = remote_auth.session_token
			pending_auth_message = null
			# Signing in goes straight to the characters; the community opens from SOCIAL in game.
			show_character()
			remote_auth.load_profile()
			remote_auth.list_friends()
			remote_auth.list_characters()
			return
	# Other account calls (password, devices, recovery codes) are handled by the security screen.
	if path.begins_with("/v1/auth/"):
		return
	if path == "/v1/profile":
		finish_profile_save(result)
		return
	if path.begins_with("/v1/profile?"):
		store_player_profile(result)
		return
	if path == "/v1/presence/heartbeat":
		return
	if path == "/v1/presence/friends":
		# Not the friends list: only who is online, so it must not reach the code below.
		if result.get("ok", false):
			PresenceProvider.apply(result, social)
		return
	if path.begins_with("/v1/messages/"):
		finish_message_call(path, result)
		return
	if path.begins_with("/v1/friends/") and path != "/v1/friends":
		finish_friend_action(result)
		return
	if not result.get("ok", false):
		return
	var before := _friends_snapshot()
	if result.has("friends"):
		social.friends = []
		social.profiles.clear()
		for friend in result.friends:
			var name = str(friend.get("username", ""))
			if name.is_empty():
				continue
			social.friends.append(name)
			social.profiles[name] = friend
			social.presence[name] = {"state":"online" if friend.get("online", false) else "offline", "game":""}
	if result.has("requests"):
		social.friend_requests = []
		for request in result.requests:
			social.receive_friend_request(str(request.get("username", request)))
	if result.has("outgoing"):
		social.outgoing = result.outgoing
	if result.has("blocked"):
		social.blocked = result.blocked
	# The list reloads every few seconds: redraw only what shows friends, and only if they changed,
	# so the page being read (and its other panels) stays as it is.
	if _friends_snapshot() == before:
		return
	if friends_page_open:
		show_friends()
	elif screen == Screen.HOME:
		var rail: Node = ui.find_child("FriendsColumn", true, false)
		if rail != null and rail.has_method("refresh_people"):
			rail.refresh_people()


## What the friends rail and Friends page show, to tell whether a reload changed anything.
func _friends_snapshot() -> String:
	return var_to_str([social.friends, social.profiles, social.friend_requests, social.outgoing, social.blocked])


## A messenger reply: keep the conversation list and the open chat up to date.
func finish_message_call(path: String, result: Dictionary):
	if not result.get("ok", false):
		if path in ["/v1/messages/send", "/v1/messages/delete", "/v1/messages/report"]:
			chat_notice = str(result.get("message", "That did not work."))
			show_chat_again()
		return
	if path == "/v1/messages/conversations":
		social.conversations = result.get("conversations", [])
		if chat_peer == "" and is_instance_valid(chat_list):
			social_screens.refresh_conversations()
		return
	if path.begins_with("/v1/messages/thread"):
		social.thread = result
		show_chat_again()
		return
	# send, delete or report succeeded: reload the open chat.
	if path == "/v1/messages/report":
		chat_notice = "Reported. A moderator will look at it."
	if chat_peer != "":
		remote_auth.open_thread(chat_peer)
		remote_auth.list_conversations()


## True when messages go through the server: signed in and the messenger module is on.
func messenger_active() -> bool:
	return social_screens.messenger_active()


## Refills only the message list, so text being typed is never lost.
func show_chat_again():
	if chat_peer != "" and is_instance_valid(chat_list):
		social_screens.fill_chat()


## A cancel, remove, block or unblock finished: say so, then reload the lists.
func finish_friend_action(result: Dictionary):
	friends_notice = "Done." if result.get("ok", false) else str(result.get("message", "That did not work."))
	remote_auth.list_friends()


func finish_profile_save(result: Dictionary):
	if result.get("ok", false) and result.has("profile"):
		social.profile = result.profile
	if is_instance_valid(pending_profile_message):
		pending_profile_message.text = "Profile saved." if result.get("ok", false) else str(result.get("message", "Could not save your profile."))

## Someone else's profile, as the server lets this player see it.
func store_player_profile(result: Dictionary):
	if not result.get("ok", false):
		if int(result.get("status", 0)) == 403 and viewing_player != "":
			social.profiles[viewing_player] = {"username":viewing_player, "user_id":"", "bio":str(result.get("message", "")), "restricted":true}
			render_player_profile(viewing_player)
		return
	if not result.has("profile"):
		return
	var profile: Dictionary = result.profile
	var name = str(profile.get("username", ""))
	social.profiles[name] = profile
	if screen == Screen.HOME and viewing_player == name:
		render_player_profile(name)


func show_auth_message(result: Dictionary, fallback: String):
	if pending_auth_message != null:
		pending_auth_message.text = str(result.get("message", fallback))


func _show_required_update(version: String, _apk_url: String):
	clear_ui()
	var root = CenterContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 300)
	panel.add_theme_stylebox_override("panel", panel_style(appearance.color_for("#0d2437ee"), appearance.color_for("#d9a957")))
	root.add_child(panel)
	content = VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)
	add_title("UPDATE REQUIRED", 28, appearance.color_for("#ffe2a0"))
	add_title("Version %s is required to continue playing." % version, 15, appearance.color_for("#c6d5dc"))
	if OS.get_name() == "Windows":
		add_title("Download the latest Windows launcher, then reopen Ironclad.", 13, appearance.color_for("#75e5d5"))
		add_button("VIEW RELEASES", func(): OS.shell_open("https://github.com/kingdru86/ironclad-3d/releases"))
	else:
		add_title("Approve the Android installer, then reopen Ironclad.", 13, appearance.color_for("#75e5d5"))
		add_button("UPDATE NOW", update_service.open_apk_update)
	add_button("CHECK AGAIN", update_service.check_for_updates)


func register_core_modules():
	registry.register_plugin("core-ui", "0.1.0", ["ui_theme", "screen_flow"], self)
	registry.register_plugin("core-world", "0.2.0", ["world_generator", "navigation", "player_controller", "third_person_camera"], self)
	registry.register_plugin("core-social", "0.1.0", ["social_provider"], self)
	registry.register_plugin("core-server", "0.1.0", ["server_session"], self)
	registry.register_plugin("core-characters", "0.1.0", ["character_service"], characters)
	registry.register_plugin("core-auth", "0.1.0", ["auth_provider", "session"], auth)


func register_manifests():
	module_manager.initialize_catalog("res://modules/modules.json", {
		"core-auth":auth,
		"core-social":social,
		"core-world":self
	})


func show_title():
	screen = Screen.TITLE
	social.set_presence("offline")
	clear_ui()
	add_version_label()
	# The title sits on the left over the city: the wordmark (or the theme's logo), then the menu.
	var column := VBoxContainer.new()
	column.name = "Title"
	column.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	column.offset_left = clampf(ui.get_viewport().get_visible_rect().size.x * 0.08, 32.0, 140.0)
	column.grow_vertical = Control.GROW_DIRECTION_BOTH
	column.add_theme_constant_override("separation", 10)
	ui.add_child(column)
	var art := game_style.logo()
	if art != null:
		var picture := TextureRect.new()
		picture.texture = art
		picture.custom_minimum_size = Vector2(520, 200)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		column.add_child(picture)
	else:
		var word := Label.new()
		word.name = "Wordmark"
		word.text = "IRONCLAD"
		word.add_theme_font_override("font", game_style.title_font(10))
		word.add_theme_font_size_override("font_size", 84)
		game_style.label(word, "title", 12)
		word.set_meta("style", "keep")
		column.add_child(word)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		column.add_child(line)
		for part in ["rule", "NEW WORLD", "rule"]:
			if part == "rule":
				var rule := ColorRect.new()
				rule.color = game_style.EDGE_LIT
				rule.custom_minimum_size = Vector2(56, 2)
				rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				line.add_child(rule)
			else:
				var sub := Label.new()
				sub.text = part
				sub.add_theme_font_override("font", game_style.title_font(8))
				sub.add_theme_font_size_override("font_size", 24)
				game_style.label(sub, "text", 6)
				sub.set_meta("style", "keep")
				line.add_child(sub)
	var tagline := Label.new()
	tagline.text = "The last city. The wilderness is waiting."
	tagline.add_theme_font_size_override("font_size", 16)
	game_style.label(tagline, "muted", 4)
	tagline.set_meta("style", "keep")
	column.add_child(tagline)
	var gap := Control.new()
	gap.custom_minimum_size.y = 26
	column.add_child(gap)
	content = VBoxContainer.new()
	content.custom_minimum_size.x = 320
	content.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	content.add_theme_constant_override("separation", 12)
	column.add_child(content)
	if LocalWorldType.available():
		add_button("SINGLE PLAYER", start_single_player)
	else:
		var single_player = Button.new()
		single_player.text = "SINGLE PLAYER  (not in this build)"
		single_player.custom_minimum_size.y = 44
		single_player.disabled = true
		content.add_child(single_player)
	add_button("MULTIPLAYER", start_multiplayer)
	add_button("SETTINGS", show_title_settings)
	add_button("QUIT", func(): get_tree().quit())
	for button: Button in content.get_children():
		button.custom_minimum_size.y = 56
		button.add_theme_font_size_override("font_size", 18)


## Gives the screens before the game (title, sign-in, register, recovery, settings, world and
## character choice) the in-game look over a still picture. The live world is not drawn behind
## them (3D rendering is paused until the game or the community pages open). Runs after a screen
## is built; the community pages and the game keep their own looks.
func dress_pregame() -> void:
	var pregame: bool = screen in [Screen.TITLE, Screen.LOGIN, Screen.CHARACTER]
	var community: bool = screen == Screen.HOME
	get_viewport().disable_3d = pregame or community
	if ui.get_child_count() == 0:
		return
	if community:
		# The dashboard dresses its own frame; only the page it holds needs the iron look.
		var shell := ui.find_child("CommunityShell", false, false)
		if shell != null:
			game_style.dress(shell.center)
			return
		pregame = true
	if not pregame:
		return
	if ui.find_child("Backdrop", false, false) == null:
		game_style.backdrop(ui, screen == Screen.TITLE, game_style.scene_art("title" if screen == Screen.TITLE else "menu"))
	game_style.dress(ui)


## Single Player: start the on-device server, point the client at it and sign in there.
func start_single_player():
	# Show the message before the world starts, so the screen is never left blank meanwhile.
	clear_ui()
	add_title("Starting your private world…", 20, appearance.color_for("#ffe2a0"))
	await get_tree().process_frame
	await get_tree().process_frame
	if not local_world.start():
		login_notice = "Single player could not start on this device."
		show_login()
		return
	remote_auth.api_url = LocalWorldType.URL
	update_service.server_url = ""
	local_world.make_owner_admin()
	var account: Dictionary = LocalWorldType.account()
	# A brand-new world has no account yet: register straight away instead of a failed sign-in.
	if local_world.has_owner():
		solo_step = "login"
		remote_auth.request_login(account["username"], account["password"])
	else:
		solo_step = "register"
		remote_auth.request_register(account["username"], account["password"])


## True while the client is signed in to the on-device world.
## True while the touch-controls module is on (it replaces the old arrow pad).
func touch_controls_on() -> bool:
	return module_manager.get_state("touch-controls") == "enabled"


func solo_mode() -> bool:
	return local_world != null and local_world.running and remote_auth.api_url == LocalWorldType.URL


## Single Player signs in with its own device account (creating it the first time) and goes
## straight to choosing a character.
func _solo_auth_completed(path: String, succeeded: bool, result: Dictionary):
	if succeeded and path in ["/v1/auth/login", "/v1/auth/register"]:
		if path == "/v1/auth/register":
			# A brand-new world: make its owner Administrator, then sign in so the account carries it.
			local_world.make_owner_admin()
			solo_step = "login"
			var owner: Dictionary = LocalWorldType.account()
			remote_auth.request_login(owner["username"], owner["password"])
			return
		solo_step = ""
		auth.account = remote_auth.account
		auth.session_token = remote_auth.session_token
		selected_server = "Single Player"
		show_character()
		return
	if path == "/v1/auth/login" and solo_step == "login":
		solo_step = "register"
		var account: Dictionary = LocalWorldType.account()
		remote_auth.request_register(account["username"], account["password"])
		return
	solo_step = ""
	login_notice = "Single player could not sign in: %s" % str(result.get("message", "unknown error"))
	show_title()


func start_multiplayer():
	remote_auth.api_url = LocalWorldType.multiplayer_url(remote_auth.api_url)
	update_service.server_url = remote_auth.api_url
	show_login()


## Settings reachable before signing in: the client version and a manual update check.
func show_title_settings():
	screen = Screen.TITLE
	clear_ui()
	var root = CenterContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 360)
	panel.add_theme_stylebox_override("panel", panel_style(appearance.color_for("#0d2437ee"), appearance.color_for("#d9a957")))
	root.add_child(panel)
	add_version_label()
	content = VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	add_title("SETTINGS", 28, appearance.color_for("#ffe2a0"))
	add_title("Client content version %s" % update_service.installed_version, 14, appearance.color_for("#75e5d5"))
	content.add_child(update_service.make_status_view(appearance.color_for("#c6d5dc")))
	var check = Button.new()
	check.text = "CHECK FOR UPDATES"
	check.custom_minimum_size.y = 44
	check.pressed.connect(update_service.check_for_updates)
	content.add_child(check)
	add_button("BACK", show_title)


func sign_out():
	social.set_presence("offline")
	remote_auth.logout()
	auth.logout()
	show_title()


## True while the window or app has lost focus or was paused by the system.
var in_background := false
var _background_time := 0.0
const BACKGROUND_TICK_SECONDS := 1.0


func _notification(what):
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		in_background = true
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]:
		in_background = false
		_background_time = 0.0


func _physics_process(delta):
	_tick_presence(delta)
	_tick_modules(delta)
	var playing = screen == Screen.GAME and movement_enabled
	camera_rig.enabled = playing
	player.enabled = playing
	if not playing:
		return
	player.camera_yaw = camera_rig.yaw
	player.touch_move = touch_move


## Generic module hook: every enabled module whose provider has app_tick(delta, app) is
## called each physics frame with this node, and app_reply(result, app) with each server reply.
## Modules decide for themselves what to do (for example only while screen is GAME); the app
## needs no module-specific code.
func _tick_modules(delta: float):
	# While the app is in the background (minimised, another app in front, phone locked) modules
	# are ticked once a second with the time that passed, to save battery and data.
	if in_background:
		_background_time += delta
		if _background_time < BACKGROUND_TICK_SECONDS:
			return
		delta = _background_time
		_background_time = 0.0
	for id in module_manager.host.ids():
		if module_manager.get_state(id) != "enabled":
			continue
		var provider = module_manager.provider_of(id)
		if provider != null and provider.has_method("app_tick"):
			provider.app_tick(delta, self)


## The dashboard's header buttons for optional modules: opens the module's own panel when the
## module is enabled and has one (`open_panel() -> bool`), otherwise shows `fallback` text.
func open_module_panel(id: String, title: String, fallback: String):
	if module_manager.get_state(id) == "enabled":
		var provider = module_manager.provider_of(id)
		if provider != null and provider.has_method("open_panel") and provider.open_panel():
			return
	show_social_section(title, fallback)


## Passes a server reply to every enabled module that listens for replies.
func _forward_reply(result: Dictionary):
	for id in module_manager.host.ids():
		if module_manager.get_state(id) != "enabled":
			continue
		var provider = module_manager.provider_of(id)
		if provider != null and provider.has_method("app_reply"):
			provider.app_reply(result, self)


## Friend presence runs only while its module is enabled and a session exists.
func _tick_presence(delta: float):
	if module_manager.get_state("messenger") == "enabled":
		var messenger = module_manager.provider_of("messenger")
		if messenger != null and messenger.has_method("tick"):
			messenger.tick(delta, remote_auth, chat_peer)
	if module_manager.get_state("presence") != "enabled":
		return
	var provider = module_manager.provider_of("presence")
	if provider != null and provider.has_method("tick"):
		provider.tick(delta, remote_auth)


## Screen API. The screens live in scripts/screens/; these keep the shell's public methods stable.

# --- ui_kit


func clear_ui():
	ui_kit.clear_ui()


func add_version_label():
	ui_kit.add_version_label()


func panel_style(color: Color, border: Color) -> StyleBoxFlat:
	return ui_kit.panel_style(color, border)


func control_style(color: Color, border: Color, radius := 6, border_width := 2) -> StyleBoxFlat:
	return ui_kit.control_style(color, border, radius, border_width)


func begin_card(card_size:Vector2):
	ui_kit.begin_card(card_size)


func add_message_label() -> Label:
	return ui_kit.add_message_label()


func add_title(text: String, size: int, color:Color):
	ui_kit.add_title(text, size, color)


func add_button(text: String, callback: Callable):
	ui_kit.add_button(text, callback)


func add_field(placeholder: String, secret := false, text := "", height := 42) -> LineEdit:
	return ui_kit.add_field(placeholder, secret, text, height)


func add_caption(text: String):
	ui_kit.add_caption(text)


func add_spacer(amount: int):
	ui_kit.add_spacer(amount)


func add_social_card(parent:Control, heading: String, body: String, action_text: String):
	ui_kit.add_social_card(parent, heading, body, action_text)


func add_hud_panel(parent:Control, position:Vector2, size:Vector2, title: String, body: String):
	ui_kit.add_hud_panel(parent, position, size, title, body)

# --- world_builder


func mat(color:Color, emission := false):
	return world_builder.mat(color, emission)


func solid_cube(pos:Vector3, size:Vector3, color:Color):
	world_builder.solid_cube(pos, size, color)


func cube(pos:Vector3, size:Vector3, color:Color):
	world_builder.cube(pos, size, color)


func cylinder(pos:Vector3, height: float, radius: float, color:Color):
	world_builder.cylinder(pos, height, radius, color)


func sphere(pos:Vector3, radius: float, color:Color):
	world_builder.sphere(pos, radius, color)


func building(pos:Vector3, size:Vector3, wall:Color, roof:Color, windows := true):
	world_builder.building(pos, size, wall, roof, windows)


func tree(pos:Vector3):
	world_builder.tree(pos)


func street_lamp(pos:Vector3):
	world_builder.street_lamp(pos)


func build_world():
	world_builder.build_world()


func build_player():
	world_builder.build_player()

# --- auth_screens


func show_login():
	auth_screens.show_login()


func show_register():
	auth_screens.show_register()


func attempt_register(user:LineEdit, passcode:LineEdit, confirm:LineEdit, message:Label):
	return auth_screens.attempt_register(user, passcode, confirm, message)


func attempt_login(user:LineEdit, passcode:LineEdit, remember_username:CheckBox, remember_device:CheckBox, message:Label):
	auth_screens.attempt_login(user, passcode, remember_username, remember_device, message)


func show_reset_password():
	auth_screens.show_reset_password()


func attempt_recovery(user:LineEdit, code:LineEdit, fresh:LineEdit, confirm:LineEdit, message:Label):
	return auth_screens.attempt_recovery(user, code, fresh, confirm, message)


func show_recovery_codes(codes: Array):
	auth_screens.show_recovery_codes(codes)


func finish_registration():
	auth_screens.finish_registration()


func show_security():
	auth_screens.show_security()


func device_unlock(message:Label):
	return auth_screens.device_unlock(message)

# --- social_screens


func dashboard_context(section: String = "HOME") -> Dictionary:
	return social_screens.dashboard_context(section)


func show_home():
	social_screens.show_home()


func social_page(title: String) -> VBoxContainer:
	return social_screens.social_page(title)


func show_social_section(title: String, description: String):
	social_screens.show_social_section(title, description)


func show_module_page(title: String, slot: String, fallback: String):
	social_screens.show_module_page(title, slot, fallback)


func show_profile():
	social_screens.show_profile()


func save_profile(display_name:LineEdit, status_edit:LineEdit, bio:TextEdit, privacy:OptionButton, message:Label):
	return social_screens.save_profile(display_name, status_edit, bio, privacy, message)


func show_player_profile(player_id: String):
	return social_screens.show_player_profile(player_id)


func render_player_profile(player_id: String):
	social_screens.render_player_profile(player_id)


func send_friend_request(player_id: String, message:Label):
	social_screens.send_friend_request(player_id, message)


func show_friends():
	social_screens.show_friends()


func show_messages_to(friend: String):
	social_screens.show_messages_to(friend)


func show_messages(selected_friend: String = ""):
	social_screens.show_messages(selected_friend)


func show_settings():
	social_screens.show_settings()

# --- game_screens


func show_character():
	character_screens.show_select()


func show_game():
	game_screens.show_game()


func build_touch_controls(parent:Control):
	game_screens.build_touch_controls(parent)


func add_jump_button(parent:Control):
	game_screens.add_jump_button(parent)


func add_move_button(parent:Container, caption: String, direction:Vector2):
	game_screens.add_move_button(parent, caption, direction)
