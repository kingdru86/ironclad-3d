extends RefCounted
## Messenger part "rooms": public chat rooms (the server's chatrooms module). It adds the
## "Chat Rooms" tab with the room list and the create-room row, the Chat toolbar button,
## and one window per room the player has joined.
## Without this part there is no rooms tab; nothing else changes.

const MessengerHub = preload("res://modules/messenger/provider.gd")
const RoomWindow = preload("res://modules/messenger/rooms/room_window.gd")
const ID := "messenger-rooms"
const TAB_ID := "rooms"

const ROOM_SECONDS := 2.0

var rooms: Array = []
var room_windows := {}  ## room id -> room window
var rooms_list: ItemList
var new_room_name: LineEdit
var _room_ids: Array = []
var _desktop


## Joins the messenger. Does nothing when the messenger is off.
func module_enable(_manager) -> bool:
	var hub = MessengerHub.hub()
	if hub != null:
		hub.register(ID, self)
	return true


## Leaves the messenger and frees the room windows. The server drops the player from those
## rooms after its idle timeout.
func module_disable(_manager) -> bool:
	_free_windows()
	var hub = MessengerHub.hub()
	if hub != null:
		hub.unregister(ID)
	rooms_list = null
	_desktop = null
	return true


## Adds the rooms tab (the list and the create-room row) and the Chat toolbar button.
## Choosing the tab asks the server for a fresh room list.
func messenger_buddy(buddy, desktop) -> void:
	_desktop = desktop
	var style = buddy.style
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", style.px(5))
	rooms_list = ItemList.new()
	rooms_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rooms_list.allow_reselect = true
	style.style_list(rooms_list)
	rooms_list.item_activated.connect(_open_room_row)
	page.add_child(rooms_list)
	var row := HBoxContainer.new()
	new_room_name = LineEdit.new()
	new_room_name.placeholder_text = "New room name"
	new_room_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_room_name.max_length = 32
	new_room_name.text_submitted.connect(func(_text): _create_room())
	row.add_child(new_room_name)
	row.add_child(style.button("CREATE", _create_room))
	page.add_child(row)
	buddy.add_tab(TAB_ID, "Chat Rooms", page, func(): desktop.app.remote_auth.list_rooms())
	buddy.add_tool("☰", "Chat", func(): buddy.show_tab(TAB_ID))
	buddy.on_refresh(_fill_rooms)


## Reloads each visible room window every ROOM_SECONDS.
func messenger_poll(delta: float, desktop) -> void:
	for id in room_windows:
		var window = room_windows[id]
		window.poll_in -= delta
		if window.poll_in <= 0.0 and window.visible:
			window.poll_in = ROOM_SECONDS
			desktop.app.remote_auth.poll_room(id, window.after)


## Handles the room replies: the list, messages, and the result of an action.
func messenger_reply(result: Dictionary, desktop) -> void:
	var path := str(result.get("path", ""))
	if path == "/v1/rooms/list" and result.get("ok", false):
		rooms = desktop.array_of(result.get("rooms"))
		desktop.refresh_buddy()
	elif path.begins_with("/v1/rooms/messages"):
		_on_room_messages(path, result, desktop)
	elif path in ["/v1/rooms/create", "/v1/rooms/kick", "/v1/rooms/topic", "/v1/rooms/say"]:
		_on_room_action(path, result, desktop)


## The session ended: frees every room window without telling the server.
func messenger_close(_owner) -> void:
	_free_windows()


## Opens (or brings forward) the window for room `id`, joins the room and loads its messages.
## Closing the window leaves the room. A window hidden with "–" stops polling, so the server
## drops the player from the room after its idle timeout.
func open_room(id: String, desktop) -> void:
	if room_windows.has(id) and is_instance_valid(room_windows[id]):
		room_windows[id].show()
		room_windows[id].grab_focus()
		return
	var app = desktop.app
	var room_name := id
	for room in rooms:
		if room.get("id", "") == id:
			room_name = str(room.get("name", id))
	var window = desktop.add_window(RoomWindow.new(), Vector2i(460, 460))
	window.build(id, room_name, str(app.remote_auth.account.get("username", "")))
	window.friends = app.social.friends
	window.say = func(room_id, text): app.remote_auth.say_in_room(room_id, text)
	window.open_chat = desktop.open_chat
	window.befriend = desktop.befriend
	window.befriend_button.visible = desktop.can_befriend()
	window.set_topic = func(room_id, topic): app.remote_auth.set_room_topic(room_id, topic)
	window.kick = func(room_id, name): app.remote_auth.kick_from_room(room_id, name)
	window.closed.connect(func(_w): room_windows.erase(id); app.remote_auth.leave_room(id))
	room_windows[id] = window
	window.show()
	app.remote_auth.join_room(id)
	app.remote_auth.poll_room(id, 0)


## Redraws the rooms list: official rooms first, then player rooms, with member counts.
## A green dot marks a room the player is currently in.
func _fill_rooms() -> void:
	if rooms_list == null or not is_instance_valid(rooms_list):
		return
	rooms_list.clear()
	_room_ids.clear()
	var official: Array = rooms.filter(func(room): return room.get("official", false))
	var player: Array = rooms.filter(func(room): return not room.get("official", false))
	_add_rooms("OFFICIAL ROOMS", official)
	_add_rooms("PLAYER ROOMS", player)
	if rooms.is_empty():
		rooms_list.add_item("Rooms are not available right now.", null, false)
		_room_ids.append("")


## Adds a heading and its rooms; nothing is added when there are no rooms.
func _add_rooms(title: String, list: Array) -> void:
	if list.is_empty():
		return
	var style = _desktop.style
	rooms_list.add_item(title, null, false)
	rooms_list.set_item_custom_fg_color(rooms_list.item_count - 1, style.muted_color())
	_room_ids.append("")
	for room in list:
		var joined: bool = room.get("joined", false)
		rooms_list.add_item("%s  (%d)" % [room.get("name", ""), int(room.get("members", 0))], style.status_dot("online" if joined else "offline"))
		_room_ids.append(str(room.get("id", "")))


## Joins and opens the room on this row. Headings and placeholder rows do nothing.
func _open_room_row(index: int) -> void:
	if _desktop != null and index < _room_ids.size() and _room_ids[index] != "":
		open_room(_room_ids[index], _desktop)


## Asks the server to create a room with the typed name. The server checks the name and the limits.
func _create_room() -> void:
	var name := new_room_name.text.strip_edges()
	if name != "" and _desktop != null:
		_desktop.app.remote_auth.create_room(name)
		new_room_name.clear()


## Shows a room reply in the room's window, or an explanation when the server refused
## (for example after the player was removed or the room closed).
func _on_room_messages(path: String, result: Dictionary, desktop) -> void:
	var id := path.get_slice("id=", 1).get_slice("&", 0).uri_decode()
	if not room_windows.has(id):
		return
	if result.get("ok", false):
		room_windows[id].friends = desktop.app.social.friends
		room_windows[id].show_messages(result)
	else:
		room_windows[id].show_messages({"messages": [{"system": true, "body": str(result.get("message", "You are not in this room."))}]})


## Reports a failed room action in the buddy list. A new room is opened as soon as it exists.
func _on_room_action(path: String, result: Dictionary, desktop) -> void:
	if not result.get("ok", false):
		desktop.buddy_notice(str(result.get("message", "That did not work.")))
	if path == "/v1/rooms/create" and result.get("ok", false):
		desktop.app.remote_auth.list_rooms()
		open_room(str(desktop.dict_of(result.get("room")).get("id", "")), desktop)


func _free_windows() -> void:
	for window in room_windows.values():
		if is_instance_valid(window):
			window.queue_free()
	room_windows.clear()
