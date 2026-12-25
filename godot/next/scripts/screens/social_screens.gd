extends "res://scripts/screens/screen_base.gd"
## Home dashboard, profiles, friends, messages and settings.


func dashboard_context(section: String = "HOME") -> Dictionary:
	var config = module_manager.get_config("community-dashboard")
	return {"appearance":appearance, "social":social, "account":auth.account, "transport":remote_auth,
		"ui_factory":module_manager.build_ui, "ui_slots":module_manager.ui_slots,
		"style":app.game_style,
		"return_to_game":app.show_game if not str(app.selected_character).is_empty() else null,
		# Closing the community goes back to the game, or to character select before playing.
		"close":app.show_game if not str(app.selected_character).is_empty() else app.show_character,
		"compact":app.get_window().size.x<760,
		"section":section, "brand":str(ProjectSettings.get_setting("ironclad/brand_name", config.get("brand", "IRONCLAD"))),
		"game_label":config.get("game_label", "New World"),
		"content_ready":func(_center): pass, "open_profile":show_player_profile,
		"message_friend":show_messages_to, "respond_request":respond_friend_request,
		"counts":unread_counts, "sign_out":app.sign_out,
		"navigation":{"HOME":show_home, "PROFILE":show_profile, "FRIENDS":show_friends, "MESSAGES":show_messages,
			"SETTINGS":show_settings, "LOGOUT":app.sign_out,
			"GROUPS":func(): show_module_page("GROUPS", "page.groups", "Groups are not available on this server."),
			"EVENTS":func(): show_module_page("EVENTS", "page.events", "Community events are not available on this server."),
			"SEARCH":func(): show_module_page("SEARCH", "page.search", "Search is not available on this server."), "NOTIFICATIONS":func(): app.open_module_panel("notifications", "NOTIFICATIONS", "No new notifications.")}}


func show_home():
	screen = ScreenIds.Screen.HOME
	social.set_presence("online")
	var center = social_page("HOME")
	var activity = module_manager.build_ui("social.activity", dashboard_context())
	if activity != null:
		center.add_child(activity)
	else:
		add_title("Welcome", 24, appearance.color_for("#f2f5f3"))


func social_page(title: String) -> VBoxContainer:
	# A community page is its own screen: leaving the game for one (SOCIAL > PROFILE) hides the
	# HUD and pauses the world until RETURN TO GAME.
	screen = ScreenIds.Screen.HOME
	clear_ui()
	var shell = module_manager.build_ui("social.shell", dashboard_context(title))
	if shell != null:
		ui.add_child(shell)
		content = shell.center
		return content
	# Independently playable baseline when optional dashboard modules are absent.
	var root = CenterContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)
	content = VBoxContainer.new()
	content.custom_minimum_size = Vector2(420, 300)
	root.add_child(content)
	add_title(title, 26, appearance.color_for("#f2f5f3"))
	add_button("HOME", show_home)
	add_button("LOG OUT", app.sign_out)
	return content


func show_social_section(title: String, description: String):
	var center = social_page(title)
	content = center
	add_title(title, 26, appearance.color_for("#ffe2a0"))
	add_title(description, 15, appearance.color_for("#c6d5dc"))
	add_spacer(12)
	add_button("BACK TO COMMUNITY", show_home)


## A dashboard page supplied by an optional module through the UI slot `slot`. When the module
## is off (or the server lacks it) the plain `fallback` text is shown instead.
func show_module_page(title: String, slot: String, fallback: String):
	if not module_manager.has_ui(slot):
		show_social_section(title, fallback)
		return
	var center = social_page(title)
	content = center
	center.add_child(module_manager.build_ui(slot, dashboard_context(title)))
	add_button("BACK TO COMMUNITY", show_home)


func show_profile():
	viewing_player = ""
	var center = social_page("PROFILE")
	content = center
	content.add_theme_constant_override("separation", 12)
	add_title("PROFILE", 28, appearance.color_for("#ffe2a0"))
	add_title(str(auth.account.get("username", "Survivor-01")), 22, appearance.color_for("#f2f5f3"))
	add_title("User ID  " + auth.format_user_id(auth.get_user_id()), 15, appearance.color_for("#75e5d5"))
	add_caption("Display name (optional)")
	var display_name = add_field("Display name", false, str(social.profile.get("display_name", "")))
	add_caption("Status")
	var status_edit = add_field("Status", false, str(social.profile.get("status", "Online")))
	var media_editor = module_manager.build_ui("profile.media-editor", dashboard_context("PROFILE"))
	if media_editor != null:
		content.add_child(media_editor)
	var showcase = module_manager.build_ui("profile.showcase", dashboard_context("PROFILE"))
	if showcase != null:
		content.add_child(showcase)
	var identity = module_manager.build_ui("profile.identity", dashboard_context("PROFILE"))
	if identity != null:
		content.add_child(identity)
	var avatar_picker = module_manager.build_ui("profile.avatar-picker", dashboard_context("PROFILE"))
	if avatar_picker != null:
		content.add_child(avatar_picker)
	add_caption("About you")
	var bio = TextEdit.new()
	bio.placeholder_text = "Tell the community about yourself"
	bio.text = str(social.profile.get("bio", ""))
	bio.custom_minimum_size.y = 120
	content.add_child(bio)
	add_caption("Who can see your profile")
	var privacy = OptionButton.new()
	for choice in app.PRIVACY_CHOICES:
		privacy.add_item(choice[1])
	for index in app.PRIVACY_CHOICES.size():
		if app.PRIVACY_CHOICES[index][0] == str(social.profile.get("privacy", "public")):
			privacy.selected = index
	content.add_child(privacy)
	var message = Label.new()
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_color_override("font_color", appearance.color_for("#ffcf88"))
	content.add_child(message)
	pending_profile_message = message
	var save = Button.new()
	save.text = "SAVE PROFILE"
	save.pressed.connect(save_profile.bind(display_name, status_edit, bio, privacy, message))
	content.add_child(save)
	add_button("BACK TO COMMUNITY", show_home)


func save_profile(display_name:LineEdit, status_edit:LineEdit, bio:TextEdit, privacy:OptionButton, message:Label):
	if remote_auth.session_token == "":
		message.text = "Sign in to save your profile."
		return
	message.text = "Saving…"
	remote_auth.update_profile({
		"display_name":display_name.text,
		"status":status_edit.text,
		"bio":bio.text,
		"privacy":app.PRIVACY_CHOICES[privacy.selected][0],
	})


func show_player_profile(player_id: String):
	if player_id == "You" or player_id == auth.account.get("username", ""):
		show_profile()
		return
	viewing_player = player_id
	if remote_auth.session_token != "":
		remote_auth.load_public_profile(player_id)
	render_player_profile(player_id)


## Draws what is known about a player. Called again when the server's answer arrives.
func render_player_profile(player_id: String):
	var profile = social.get_profile(player_id)
	var center = social_page("PLAYER PROFILE")
	content = center
	content.add_theme_constant_override("separation", 12)
	var context = dashboard_context("PROFILE")
	context["media_username"] = player_id
	var pictures = module_manager.build_ui("profile.media-view", context)
	if pictures != null:
		content.add_child(pictures)
	context["showcase_user"] = player_id
	var showcase = module_manager.build_ui("profile.showcase", context)
	if showcase != null:
		content.add_child(showcase)
	context["identity_user"] = player_id
	var identity = module_manager.build_ui("profile.identity", context)
	if identity != null:
		content.add_child(identity)
	var shown_name = str(profile.get("display_name", "")) if str(profile.get("display_name", "")) != "" else str(profile.username)
	add_title("PLAYER PROFILE", 26, appearance.color_for("#ffe2a0"))
	add_title(shown_name, 23, appearance.color_for("#f2f5f3"))
	add_title("@" + str(profile.username), 14, appearance.color_for("#c6d5dc"))
	add_title("ID  " + str(profile.user_id), 16, appearance.color_for("#ffe2a0"))
	add_title(social.presence_text(player_id), 15, appearance.color_for("#75e5d5"))
	var about = "This profile is hidden by its owner." if profile.get("restricted", false) else str(profile.bio)
	add_title(about, 14, appearance.color_for("#c6d5dc"))
	var message = Label.new()
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.add_theme_color_override("font_color", appearance.color_for("#ffcf88"))
	content.add_child(message)
	var request = Button.new()
	request.text = "SEND FRIEND REQUEST"
	request.disabled = player_id in social.friends
	request.pressed.connect(send_friend_request.bind(player_id, message))
	content.add_child(request)
	add_button("BACK TO COMMUNITY", show_home)


func send_friend_request(player_id: String, message:Label):
	var local_result = social.send_friend_request(player_id)
	message.text = local_result.message
	if local_result.ok and remote_auth.session_token != "":
		remote_auth.send_friend_request(player_id)


func show_friends():
	var center = social_page("FRIENDS")
	app.friends_page_open = true
	content = center
	content.add_theme_constant_override("separation", 10)
	add_title("FRIENDS", 28, appearance.color_for("#ffe2a0"))
	var message = Label.new()
	message.add_theme_color_override("font_color", appearance.color_for("#ffcf88"))
	message.text = app.friends_notice
	app.friends_notice = ""
	content.add_child(message)
	var lookup_row = HBoxContainer.new()
	content.add_child(lookup_row)
	var lookup = LineEdit.new()
	lookup.placeholder_text = "Find a player by 7-digit User ID"
	lookup.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lookup_row.add_child(lookup)
	var find = Button.new()
	find.text = "VIEW PROFILE"
	lookup_row.add_child(find)
	var add_by_id = Button.new()
	add_by_id.text = "ADD"
	lookup_row.add_child(add_by_id)
	find.pressed.connect(func():
		var result = auth.find_account_by_user_id(lookup.text)
		if result.is_empty():
			message.text = "No player was found for that User ID."
		else:
			show_player_profile(result.username)
	)
	add_by_id.pressed.connect(func():
		var result = auth.find_account_by_user_id(lookup.text)
		if result.is_empty():
			message.text = "No player was found for that User ID."
		else:
			message.text = social.send_friend_request("%s (%s)" % [result.username, auth.format_user_id(result.user_id)]).message
	)
	var add_row = HBoxContainer.new()
	content.add_child(add_row)
	var name = LineEdit.new()
	name.placeholder_text = "Player name"
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_row.add_child(name)
	var add = Button.new()
	add.text = "ADD FRIEND"
	add.pressed.connect(func(): var result = social.add_friend(name.text); name.text = ""; message.text = result.message; show_friends())
	add_row.add_child(add)
	var requests_title = Label.new()
	requests_title.text = "FRIEND REQUESTS"
	requests_title.add_theme_font_size_override("font_size", 16)
	requests_title.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
	content.add_child(requests_title)
	for request in social.friend_requests:
		var request_row = HBoxContainer.new()
		var request_label = Label.new()
		request_label.text = ("Incoming from " if request.direction == "incoming" else "Pending to ") + str(request.from if request.direction == "incoming" else request.target)
		request_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		request_row.add_child(request_label)
		if request.direction == "incoming":
			var accept = Button.new()
			accept.text = "ACCEPT"
			accept.pressed.connect(func():
				var local_result = social.accept_friend_request(request.id)
				if remote_auth.session_token != "":
					remote_auth.respond_friend_request(str(request.from), true)
					show_friends()
			); request_row.add_child(accept)
			var decline = Button.new()
			decline.text = "REFUSE"
			decline.pressed.connect(func():
				social.decline_friend_request(request.id)
				if remote_auth.session_token != "":
					remote_auth.respond_friend_request(str(request.from), false)
					show_friends()
			); request_row.add_child(decline)
		else:
			var pending = Label.new()
			pending.text = "PENDING"
			pending.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
			request_row.add_child(pending)
		content.add_child(request_row)
	var friends_title = Label.new()
	friends_title.text = "FRIENDS"
	friends_title.add_theme_font_size_override("font_size", 16)
	friends_title.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
	content.add_child(friends_title)
	for friend in social.friends:
		var friend_presence = social.get_presence(str(friend))
		var friend_profile = social.get_profile(str(friend))
		var row = HBoxContainer.new()
		var details = VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var label = Button.new()
		label.text = "●  %s  •  %s" % [friend, social.presence_text(str(friend))]
		label.alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.add_theme_color_override("font_color", Color("#13d99b") if friend_presence.state != "offline" else Color("#788b93"))
		label.add_theme_stylebox_override("normal", control_style(Color("#12344400"), Color("#12344400"), 4, 0))
		label.pressed.connect(func(): show_player_profile(str(friend)))
		details.add_child(label)
		var friend_id = Button.new()
		friend_id.text = "ID  " + str(friend_profile.user_id)
		friend_id.alignment = HORIZONTAL_ALIGNMENT_LEFT
		friend_id.add_theme_font_size_override("font_size", 11)
		friend_id.add_theme_color_override("font_color", appearance.color_for("#9eb6c0"))
		friend_id.add_theme_stylebox_override("normal", control_style(Color("#12344400"), Color("#12344400"), 4, 0))
		friend_id.pressed.connect(func(): show_player_profile(str(friend)))
		details.add_child(friend_id)
		row.add_child(details)
		var chat = Button.new()
		chat.text = "CHAT"
		chat.add_theme_font_size_override("font_size", 13)
		chat.pressed.connect(func(): show_messages_to(str(friend)))
		row.add_child(chat)
		var friend_key = str(friend_profile.get("user_id", friend))
		row.add_child(friend_action_button("REMOVE", func(): remote_auth.remove_friend(friend_key)))
		row.add_child(friend_action_button("BLOCK", func(): remote_auth.block_user(friend_key)))
		content.add_child(row)
	_add_friend_card_section("SENT REQUESTS", social.outgoing, "CANCEL", func(key): remote_auth.cancel_friend_request(key))
	_add_friend_card_section("BLOCKED PLAYERS", social.blocked, "UNBLOCK", func(key): remote_auth.unblock_user(key))
	add_button("BACK TO COMMUNITY", func():
		app.friends_page_open = false
		show_home()
	)


## Unread counts for the community's top bar: messages, notifications and friend requests.
func unread_counts() -> Dictionary:
	var desktop = app.get("messenger_desktop")
	var alerts = module_manager.build_ui("hub.count.NOTIFICATIONS", {})
	return {"MESSAGES": int(desktop.get("unread_total")) if desktop != null else 0,
		"NOTIFICATIONS": int(alerts) if alerts is int else 0,
		"FRIENDS": social.friend_requests.filter(func(r): return r is Dictionary and r.get("direction") == "incoming" and r.get("status", "pending") == "pending").size()}


## Theme and header banner, each chosen on its own and kept on this device.
func _appearance_settings() -> void:
	add_title("Appearance", 18, appearance.accent())
	var themes := OptionButton.new()
	themes.name = "ThemePicker"
	for index in appearance.THEMES.size():
		themes.add_item("Theme: " + str(appearance.THEMES[index][1]), index)
		if appearance.THEMES[index][0] == appearance.selected:
			themes.selected = index
	themes.item_selected.connect(func(index: int): appearance.select_theme(str(appearance.THEMES[index][0])))
	content.add_child(themes)
	var headers := OptionButton.new()
	headers.name = "HeaderPicker"
	var header_ids: Array = ["theme"]
	headers.add_item("Header: match the theme")
	for entry: Array in appearance.THEMES:
		if not str(appearance.definitions[entry[0]].gemstone).is_empty():
			header_ids.append(entry[0])
			headers.add_item("Header: " + str(appearance.definitions[entry[0]].label))
	headers.selected = maxi(header_ids.find(appearance.selected_header), 0)
	headers.item_selected.connect(func(index: int): appearance.select_header(str(header_ids[index])))
	content.add_child(headers)


## Accepts or refuses an incoming friend request (here and, when signed in, on the server),
## then redraws Home.
func respond_friend_request(request: Dictionary, accept: bool) -> void:
	if accept:
		social.accept_friend_request(str(request.get("id", "")))
	else:
		social.decline_friend_request(str(request.get("id", "")))
	if remote_auth.session_token != "":
		remote_auth.respond_friend_request(str(request.get("from", "")), accept)
	if screen == ScreenIds.Screen.HOME:
		show_home()


## A button that runs a friend action for the signed-in server account, and does
## nothing offline. The reply refreshes the lists (see bootstrap.finish_friend_action).
func friend_action_button(text: String, action: Callable) -> Button:
	var button = Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 13)
	button.pressed.connect(func():
		if remote_auth.session_token != "":
			action.call()
	)
	return button


## A titled list of player cards, each with one action button. Shows nothing when empty.
func _add_friend_card_section(title: String, cards: Array, action_text: String, action: Callable) -> void:
	if cards.is_empty():
		return
	var heading = Label.new()
	heading.text = title
	heading.add_theme_font_size_override("font_size", 16)
	heading.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
	content.add_child(heading)
	for card in cards:
		var row = HBoxContainer.new()
		var label = Label.new()
		label.text = "%s  (ID %s)" % [card.get("username", ""), card.get("user_id", "")]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var key = str(card.get("user_id", card.get("username", "")))
		row.add_child(friend_action_button(action_text, func(): action.call(key)))
		content.add_child(row)


func show_messages_to(friend: String):
	show_messages(friend)


## True when messages go through the server: signed in and the messenger module is on.
func messenger_active() -> bool:
	return remote_auth.session_token != "" and module_manager.get_state("messenger") == "enabled"


## The server-backed Messages screen: the conversation list, then one open chat.
func show_chat(peer: String = ""):
	var center = social_page("MESSAGES")
	content = center
	content.add_theme_constant_override("separation", 10)
	add_title("MESSAGES", 28, appearance.color_for("#ffe2a0"))
	app.chat_peer = peer
	app.chat_list = VBoxContainer.new()
	app.chat_list.add_theme_constant_override("separation", 6)
	content.add_child(app.chat_list)
	if peer == "":
		remote_auth.list_conversations()
		fill_conversations()
		add_button("BACK TO COMMUNITY", show_home)
		return
	social.thread = {}
	remote_auth.open_thread(peer)
	var compose = TextEdit.new()
	compose.placeholder_text = "Write a message"
	compose.custom_minimum_size.y = 80
	content.add_child(compose)
	var send = Button.new()
	send.text = "SEND"
	send.pressed.connect(func():
		var text: String = compose.text.strip_edges()
		if text != "":
			remote_auth.send_chat_message(peer, text)
			compose.text = ""
	)
	content.add_child(send)
	add_button("ALL CONVERSATIONS", func(): show_chat(""))
	fill_chat()


## Draws the open chat into app.chat_list. Safe to call again whenever data arrives.
func fill_chat():
	var list: VBoxContainer = app.chat_list
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var heading = Label.new()
	heading.text = "Chat with %s" % str(social.thread.get("peer", {}).get("username", app.chat_peer))
	heading.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
	list.add_child(heading)
	if app.chat_notice != "":
		var notice = Label.new()
		notice.text = app.chat_notice
		notice.add_theme_color_override("font_color", appearance.color_for("#ffcf88"))
		list.add_child(notice)
		app.chat_notice = ""
	var messages: Array = social.thread.get("messages", [])
	if messages.is_empty():
		var empty = Label.new()
		empty.text = "No messages yet. Say hello."
		list.add_child(empty)
	for message in messages:
		list.add_child(_chat_row(message))


func _chat_row(message: Dictionary) -> Control:
	var row = HBoxContainer.new()
	var label = Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var deleted: bool = message.get("deleted", false)
	label.text = "(message deleted)" if deleted else str(message.get("body", ""))
	if message.get("mine", false):
		label.text = "You: " + label.text
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.add_theme_color_override("font_color", appearance.color_for("#ffe2a0"))
	row.add_child(label)
	var peer: String = app.chat_peer
	var id: int = int(message.get("id", 0))
	if not deleted and message.get("mine", false):
		row.add_child(friend_action_button("DELETE", func(): remote_auth.delete_chat_message(peer, id)))
	elif not deleted:
		row.add_child(friend_action_button("REPORT", func(): remote_auth.report_chat_message(peer, id, "Reported from chat")))
	return row


func refresh_conversations():
	for child in app.chat_list.get_children():
		app.chat_list.remove_child(child)
		child.queue_free()
	fill_conversations()


## The list of conversations with unread counts. Opens a chat when one is tapped.
func fill_conversations():
	var list: VBoxContainer = app.chat_list
	if social.conversations.is_empty():
		var empty = Label.new()
		empty.text = "No conversations yet. Open a friend and tap CHAT."
		list.add_child(empty)
	for row in social.conversations:
		var peer: String = str(row.get("peer", {}).get("username", ""))
		var unread: int = int(row.get("unread", 0))
		var button = Button.new()
		button.text = "%s%s  —  %s" % [peer, "  (%d new)" % unread if unread > 0 else "", str(row.get("last", {}).get("body", ""))]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.pressed.connect(func(): show_chat(peer))
		list.add_child(button)


func show_messages(selected_friend: String = ""):
	if messenger_active():
		show_chat(selected_friend)
		return
	var center = social_page("MESSAGES")
	content = center
	content.add_theme_constant_override("separation", 10)
	add_title("MESSAGES", 28, appearance.color_for("#ffe2a0"))
	var target = LineEdit.new()
	target.placeholder_text = "Friend name"
	target.text = selected_friend
	content.add_child(target)
	var body = TextEdit.new()
	body.placeholder_text = "Write a message"
	body.custom_minimum_size.y = 110
	content.add_child(body)
	var result = Label.new()
	result.add_theme_color_override("font_color", appearance.color_for("#ffcf88"))
	content.add_child(result)
	var send = Button.new()
	send.text = "SEND MESSAGE"
	send.pressed.connect(func(): result.text = social.send_message(target.text, body.text).message; body.text = "")
	content.add_child(send)
	for item in social.messages:
		add_social_card(content, "%s → %s  •  %s" % [item.from, item.to, item.age], item.body, "CHAT")
	add_button("BACK TO COMMUNITY", show_home)


func show_settings():
	var center = social_page("SETTINGS")
	content = center
	content.add_theme_constant_override("separation", 14)
	add_title("SETTINGS", 28, appearance.accent())
	add_button("ACCOUNT & SECURITY", app.show_security)
	# Staff only: the console appears for accounts holding a staff permission and when the module is on.
	var held = auth.account.get("permissions", [])
	var is_staff: bool = typeof(held) == TYPE_ARRAY and (held.has("accounts.read") or held.has("audit.read") or held.has("content.moderate"))
	# In Single Player the player owns the world, so it is their admin panel.
	var console_title := "ADMIN PANEL" if app.solo_mode() else "STAFF CONSOLE"
	if is_staff and module_manager.has_ui("page.staff"):
		add_button(console_title, func(): show_module_page(console_title, "page.staff", "The admin panel is not available."))
	# Graphics section, supplied by the performance-guard module when it is on.
	var graphics = module_manager.build_ui("settings.graphics", dashboard_context("SETTINGS"))
	if graphics != null:
		content.add_child(graphics)
	var activity_preferences = module_manager.build_ui("social.preferences", dashboard_context("SETTINGS"))
	if activity_preferences != null:
		content.add_child(activity_preferences)
	_appearance_settings()
	add_title("Client updates", 18, appearance.accent())
	content.add_child(update_service.make_status_view(appearance.color_for("#c6d5dc")))
	var check_updates = Button.new()
	check_updates.text = "CHECK FOR CONTENT UPDATES"
	check_updates.pressed.connect(update_service.check_for_updates)
	content.add_child(check_updates)
	var reload_client = Button.new()
	reload_client.text = "RELOAD CLIENT"
	reload_client.pressed.connect(func(): app.get_tree().reload_current_scene())
	content.add_child(reload_client)
	add_button("BACK TO COMMUNITY", show_home)
