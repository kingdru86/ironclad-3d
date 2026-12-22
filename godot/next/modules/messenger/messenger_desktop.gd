extends CanvasLayer
## The pop-out messenger: a small launcher, the buddy list and one window per
## conversation or chat room. It floats above every screen, including the 3D world.
##
## It talks to the server only through the app's remote service, and only while the
## messenger module is on and a player is signed in. When that stops being true every
## window is closed. It does the polling for all windows (they only draw what they are
## given) and skips a polling round whenever MAX_QUEUE requests are already waiting.

const BuddyWindow = preload("res://modules/messenger/buddy_window.gd")
const ChatWindow = preload("res://modules/messenger/chat_window.gd")
const RoomWindow = preload("res://modules/messenger/room_window.gd")
const MessengerStyle = preload("res://modules/messenger/messenger_style.gd")

const LIST_SECONDS := 20.0
const CHAT_SECONDS := 3.0
const ROOM_SECONDS := 2.0
const MAX_QUEUE := 6
## At most this many chat windows open by themselves for one list refresh, so a player
## returning to many unread chats is not buried in windows.
const MAX_AUTO_POPUPS := 3

const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
## The screens that show the launcher button.
const LAUNCHER_ON := [ScreenIds.Screen.HOME, ScreenIds.Screen.GAME_SELECT]

var app
var style
var rooms: Array = []
var launcher: Button
var buddy
var chats := {}  ## friend name -> chat window
var room_windows := {}  ## room id -> room window
var _list_timer := LIST_SECONDS
var _visible_check := 0.0
var _known_unread := {}
var _opened := 0
## Names whose friend request from a room window is still waiting for the server's answer.
## Replies come back in the order requests were sent, so the oldest name is answered first.
var _pending_friend_requests: Array = []


## Creates the launcher button and starts listening to server replies. Called once by the app.
func setup(owner_app) -> void:
	app = owner_app
	layer = 90
	style = MessengerStyle.new(app.appearance, _screen_zoom(), app.get("game_style"))
	launcher = Button.new()
	launcher.text = "✉  MESSENGER"
	launcher.add_theme_font_size_override("font_size", style.px(12))
	launcher.focus_mode = Control.FOCUS_NONE
	var game_style = app.get("game_style")
	if game_style != null:
		game_style.button(launcher)
	else:
		launcher.add_theme_color_override("font_color", app.appearance.token("on_accent"))
		var box := StyleBoxFlat.new()
		box.bg_color = app.appearance.accent()
		box.set_corner_radius_all(style.px(16))
		box.set_content_margin_all(style.px(7))
		launcher.add_theme_stylebox_override("normal", box)
		launcher.add_theme_stylebox_override("hover", box)
		launcher.add_theme_stylebox_override("pressed", box)
	launcher.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	launcher.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	launcher.grow_vertical = Control.GROW_DIRECTION_BEGIN
	launcher.offset_right = -style.px(10)
	launcher.offset_bottom = -style.px(10)
	launcher.pressed.connect(toggle_buddy_list)
	launcher.visible = false
	add_child(launcher)
	app.remote_auth.completed.connect(_on_reply)


## True while the messenger module is on and a player is signed in.
func active() -> bool:
	return app.messenger_active()


## The launcher button: creates the buddy list the first time, then shows or hides it.
func toggle_buddy_list() -> void:
	if buddy == null or not is_instance_valid(buddy):
		buddy = BuddyWindow.new()
		app.add_child(buddy)
		buddy.setup(style, "IRONCLAD MESSENGER", _fit(Vector2i(320, 600)), Vector2i(style.px(10), style.px(60)))
		buddy.build(self, app)
		refresh_all()
		buddy.show()
	elif buddy.visible:
		buddy.hide()
	else:
		buddy.show()
		buddy.grab_focus()
		refresh_all()


## Sets the presence state ("online", "away" or "invisible") through the presence module.
## Does nothing when that module is off.
func set_status(state: String) -> void:
	var provider = app.module_manager.modules.get("presence", {}).get("provider")
	if provider != null and provider.has_method("set_state"):
		provider.set_state(state)


## Requests fresh friends, presence-aware friend data and conversations, and redraws the buddy list.
func refresh_all() -> void:
	app.remote_auth.list_friends()
	app.remote_auth.list_conversations()
	if buddy != null and is_instance_valid(buddy):
		buddy.refresh()


## Requests the room list; the reply updates the buddy list.
func refresh_rooms() -> void:
	app.remote_auth.list_rooms()


## Opens (or brings forward) the private chat window for `friend` and loads the conversation.
func open_chat(friend: String) -> void:
	if chats.has(friend) and is_instance_valid(chats[friend]):
		chats[friend].show()
		chats[friend].grab_focus()
		return
	var window = ChatWindow.new()
	app.add_child(window)
	window.setup(style, "", _fit(Vector2i(340, 440)), _next_position())
	window.build(friend)
	window.send_message = func(peer, text): app.remote_auth.send_chat_message(peer, text)
	window.report_message = func(peer, id, reason): app.remote_auth.report_chat_message(peer, id, reason)
	window.closed.connect(func(_w): chats.erase(friend))
	chats[friend] = window
	window.show()
	app.remote_auth.open_thread(friend)


## Opens (or brings forward) the window for room `id`, joins the room and loads its messages.
## Closing the window leaves the room. A window hidden with "–" stops polling, so the server
## drops the player from the room after its idle timeout.
func open_room(id: String) -> void:
	if room_windows.has(id) and is_instance_valid(room_windows[id]):
		room_windows[id].show()
		room_windows[id].grab_focus()
		return
	var room_name := id
	for room in rooms:
		if room.get("id", "") == id:
			room_name = str(room.get("name", id))
	var window = RoomWindow.new()
	app.add_child(window)
	window.setup(style, "", _fit(Vector2i(460, 460)), _next_position())
	window.build(id, room_name, str(app.remote_auth.account.get("username", "")))
	window.friends = app.social.friends
	window.say = func(room_id, text): app.remote_auth.say_in_room(room_id, text)
	window.open_chat = open_chat
	window.befriend = _send_friend_request
	window.set_topic = func(room_id, topic): app.remote_auth.set_room_topic(room_id, topic)
	window.kick = func(room_id, name): app.remote_auth.kick_from_room(room_id, name)
	window.closed.connect(func(_w): room_windows.erase(id); app.remote_auth.leave_room(id))
	room_windows[id] = window
	window.show()
	app.remote_auth.join_room(id)
	app.remote_auth.poll_room(id, 0)


## Sends a friend request and says it is on its way. `_on_friend_request` replaces that
## notice with "sent" or the server's reason once the answer arrives.
func _send_friend_request(name: String) -> void:
	_pending_friend_requests.append(name)
	app.remote_auth.send_friend_request(name)
	buddy_notice("Sending a friend request to %s…" % name)


## Shows the server's answer to the oldest friend request sent from a room window.
## Requests sent from elsewhere in the app are not tracked here and are ignored.
func _on_friend_request(result: Dictionary) -> void:
	if _pending_friend_requests.is_empty():
		return
	var name := str(_pending_friend_requests.pop_front())
	if result.get("ok", false):
		buddy_notice("Friend request sent to %s." % name)
	else:
		buddy_notice(str(result.get("message", "The friend request to %s was not sent." % name)))


## Shows one line of text at the bottom of the buddy list, if it is open.
func buddy_notice(text: String) -> void:
	if buddy != null and is_instance_valid(buddy):
		buddy.notify(text)


## Converts a size given in screen pixels into app units and limits it to the visible area
## (leaving room for the launcher and the edges).
func _fit(wanted_pixels: Vector2i) -> Vector2i:
	var area := Vector2i(app.get_viewport().get_visible_rect().size)
	var wanted := Vector2i(style.px(wanted_pixels.x), style.px(wanted_pixels.y))
	return Vector2i(mini(wanted.x, area.x - style.px(16)), mini(wanted.y, area.y - style.px(110)))


## Screen pixels to app units: the app's virtual space is shrunk onto small screens.
func _screen_zoom() -> float:
	var virtual_width: float = app.get_viewport().get_visible_rect().size.x
	return virtual_width / maxf(1.0, float(app.get_viewport().get_window().size.x))


## A start position that moves a little for each new window, so they do not sit exactly on top of each other.
func _next_position() -> Vector2i:
	_opened += 1
	return Vector2i(style.px(30 + (_opened % 6) * 18), style.px(90 + (_opened % 6) * 18))


## Every frame: shows or hides the launcher (twice a second), and sends the polls that are due.
func _process(delta: float) -> void:
	_visible_check += delta
	if _visible_check >= 0.5:
		_visible_check = 0.0
		## Only on the signed-in community pages; in the world SOCIAL > MESSENGER opens it.
		launcher.visible = active() and app.screen in LAUNCHER_ON
		if not active():
			_close_everything()
			return
	if not active() or app.remote_auth.queued_requests.size() >= MAX_QUEUE:
		return
	_list_timer += delta
	if _list_timer >= LIST_SECONDS:
		_list_timer = 0.0
		refresh_all()
	for friend in chats:
		var window = chats[friend]
		window.poll_in -= delta
		if window.poll_in <= 0.0 and window.visible:
			window.poll_in = CHAT_SECONDS
			app.remote_auth.open_thread(friend)
	for id in room_windows:
		var window = room_windows[id]
		window.poll_in -= delta
		if window.poll_in <= 0.0 and window.visible:
			window.poll_in = ROOM_SECONDS
			app.remote_auth.poll_room(id, window.after)


## Frees every messenger window without telling the server (the session has ended).
func _close_everything() -> void:
	for window in chats.values() + room_windows.values():
		if is_instance_valid(window):
			window.queue_free()
	chats.clear()
	room_windows.clear()
	if buddy != null and is_instance_valid(buddy):
		buddy.queue_free()
		buddy = null


## Every reply from the server passes through here; only messenger paths matter.
func _on_reply(result: Dictionary) -> void:
	var path := str(result.get("path", ""))
	if path.begins_with("/v1/messages/thread"):
		_on_thread(result)
	elif path == "/v1/messages/conversations" and result.get("ok", false):
		_on_conversations(result)
	elif path == "/v1/messages/send" and not result.get("ok", false):
		_notice_all_chats(str(result.get("message", "That message was not sent.")))
	elif path == "/v1/messages/report":
		_notice_all_chats("Report sent. A moderator can review it." if result.get("ok", false) else str(result.get("message", "The report was not sent.")))
	elif path == "/v1/friends/request":
		_on_friend_request(result)
	elif path == "/v1/rooms/list" and result.get("ok", false):
		rooms = _dicts(result.get("rooms"))
		if buddy != null and is_instance_valid(buddy):
			buddy.refresh()
	elif path.begins_with("/v1/rooms/messages"):
		_on_room_messages(path, result)
	elif path in ["/v1/rooms/create", "/v1/rooms/kick", "/v1/rooms/topic", "/v1/rooms/say"]:
		_on_room_action(path, result)
	elif path == "/v1/friends" or path == "/v1/presence/friends":
		if buddy != null and is_instance_valid(buddy):
			buddy.refresh()


## Shows a thread reply in the window of the player it belongs to, if that window is open.
func _on_thread(result: Dictionary) -> void:
	var peer := str(_dict(result.get("peer")).get("username", ""))
	if result.get("ok", false) and chats.has(peer):
		chats[peer].show_thread(_dicts(result.get("messages")))
		chats[peer].show_notice("")


## Handles the conversation list: opens a chat window for friends with new unread messages
## (when the buddy list is open and "Pop up new messages" is on, at most MAX_AUTO_POPUPS at a
## time), redraws the buddy list and shows the total unread count on the launcher.
func _on_conversations(result: Dictionary) -> void:
	var popped := 0
	for row in _array(result.get("conversations")):
		var peer := str(_dict(_dict(row).get("peer")).get("username", ""))
		var unread := int(_dict(row).get("unread", 0))
		var may_pop: bool = buddy != null and is_instance_valid(buddy) and buddy.pop_up_messages
		if peer != "" and unread > int(_known_unread.get(peer, 0)) and may_pop and not chats.has(peer) and popped < MAX_AUTO_POPUPS:
			open_chat(peer)
			popped += 1
		_known_unread[peer] = unread
	if buddy != null and is_instance_valid(buddy):
		buddy.refresh()
	var total := int(result.get("unread", 0))
	launcher.text = "✉  MESSENGER" + ("  (%d)" % total if total > 0 else "")


## Shows a room reply in the room's window, or an explanation when the server refused
## (for example after the player was removed or the room closed). The window keeps polling;
## the same explanation is shown once, not after every failed poll.
func _on_room_messages(path: String, result: Dictionary) -> void:
	var id := path.get_slice("id=", 1).get_slice("&", 0).uri_decode()
	if not room_windows.has(id):
		return
	if result.get("ok", false):
		room_windows[id].friends = app.social.friends
		room_windows[id].show_messages(result)
	else:
		room_windows[id].show_error(str(result.get("message", "You are not in this room.")))


## Reports a failed room action in the buddy list. A new room is opened as soon as it exists.
func _on_room_action(path: String, result: Dictionary) -> void:
	if not result.get("ok", false):
		buddy_notice(str(result.get("message", "That did not work.")))
	if path == "/v1/rooms/create" and result.get("ok", false):
		refresh_rooms()
		open_room(str(_dict(result.get("room")).get("id", "")))


## Shows a line of status text in every open chat window. A reply does not say which window
## asked, so every window shows it.
func _notice_all_chats(text: String) -> void:
	for window in chats.values():
		window.show_notice(text)


## The value when it is a dictionary, otherwise an empty one, so an unexpected reply cannot crash the UI.
func _dict(value) -> Dictionary:
	return value if typeof(value) == TYPE_DICTIONARY else {}


## The value when it is an array, otherwise an empty one.
func _array(value) -> Array:
	return value if typeof(value) == TYPE_ARRAY else []


## Only the dictionaries in the value when it is an array, otherwise an empty array, so
## windows that read fields from each entry never meet a number or a string.
func _dicts(value) -> Array:
	return _array(value).filter(func(entry): return typeof(entry) == TYPE_DICTIONARY)
