extends "res://modules/messenger/messenger_window.gd"
## The main messenger window: your status, your friends, and the chat rooms.
## Double-click a friend for a private window; double-click a room to join it.
## It only draws what the app already knows (friends, presence, conversations and the room
## list that the desktop fetched); every action goes back through `desktop`.

const SHOW_FRIENDS := 0
const SHOW_ROOMS := 1

var desktop
var app
var friends_list: ItemList
var rooms_list: ItemList
var friends_tab: Button
var rooms_tab: Button
var new_room_row: HBoxContainer
var new_room_name: LineEdit
var status_line: Label
var name_label: Label
var status_choice: OptionButton
var show_offline := true
var pop_up_messages := true
var _tab := SHOW_FRIENDS
var _friend_names: Array = []
var _room_ids: Array = []


## Builds the menu bar, profile header, tabs, toolbar and the two lists.
func build(owner_desktop, owner_app) -> void:
	desktop = owner_desktop
	app = owner_app
	set_heading("IRONCLAD MESSENGER")
	body.add_child(_menu_bar())
	body.add_child(_profile_header())
	body.add_child(_tabs())
	body.add_child(_toolbar())
	friends_list = _make_list()
	friends_list.item_activated.connect(_open_friend)
	body.add_child(friends_list)
	rooms_list = _make_list()
	rooms_list.item_activated.connect(_open_room)
	body.add_child(rooms_list)
	new_room_row = HBoxContainer.new()
	new_room_name = LineEdit.new()
	new_room_name.placeholder_text = "New room name"
	new_room_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_room_name.max_length = 32
	new_room_name.text_submitted.connect(func(_text): _create_room())
	new_room_row.add_child(new_room_name)
	new_room_row.add_child(style.button("CREATE", _create_room))
	body.add_child(new_room_row)
	status_line = style.label("", 12, true)
	body.add_child(status_line)
	_select_tab(SHOW_FRIENDS)


## Shows one line of status text at the bottom of the window.
func notify(text: String) -> void:
	status_line.text = text


## Redraws both lists from the latest data.
func refresh() -> void:
	name_label.text = _my_name()
	_fill_friends()
	_fill_rooms()


## The signed-in player's account name.
func _my_name() -> String:
	return str(app.remote_auth.account.get("username", "You"))


## The Messenger / View / Contacts / Help menus. View holds two switches; Contacts and the
## friends toolbar button both open the app's friends page.
func _menu_bar() -> HBoxContainer:
	var bar := HBoxContainer.new()
	var messenger := _menu("Messenger", ["Online", "Away", "Invisible", "-", "Close messenger"])
	messenger.id_pressed.connect(func(id):
		if id < 3:
			desktop.set_status(["online", "away", "invisible"][id])
			status_choice.select(id)
		elif id == 4:
			close()
	)
	var view := _menu("View", ["Show offline friends", "Pop up new messages"])
	view.set_item_as_checkable(0, true)
	view.set_item_checked(0, true)
	view.set_item_as_checkable(1, true)
	view.set_item_checked(1, true)
	view.id_pressed.connect(func(id):
		view.toggle_item_checked(id)
		if id == 0:
			show_offline = view.is_item_checked(0)
			_fill_friends()
		else:
			pop_up_messages = view.is_item_checked(1)
	)
	var contacts := _menu("Contacts", ["Add or remove friends…", "Blocked players…"])
	contacts.id_pressed.connect(func(_id): app.show_friends())
	var help := _menu("Help", ["About Messenger"])
	help.id_pressed.connect(func(_id): notify("Double-click a friend to chat. Rooms are public."))
	for popup in [messenger, view, contacts, help]:
		bar.add_child(popup.get_parent())
	return bar


## One drop-down menu; the item "-" becomes a separator. Returns its popup.
func _menu(title: String, items: Array) -> PopupMenu:
	var button := MenuButton.new()
	button.text = title
	button.flat = true
	button.add_theme_font_size_override("font_size", style.px(12))
	button.add_theme_color_override("font_color", style.text_color())
	var popup := button.get_popup()
	for item in items:
		if item == "-":
			popup.add_separator()
		else:
			popup.add_item(item)
	return popup


## The player's initial in a circle, their name and the Online / Away / Invisible choice.
func _profile_header() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", style.card_style(8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", style.px(8))
	card.add_child(row)
	var badge := PanelContainer.new()
	var circle := StyleBoxFlat.new()
	circle.bg_color = style.appearance.accent()
	circle.set_corner_radius_all(style.px(22))
	badge.add_theme_stylebox_override("panel", circle)
	badge.custom_minimum_size = Vector2(style.px(44), style.px(44))
	var initial: Label = style.label(_my_name().left(1).to_upper(), 20)
	initial.add_theme_color_override("font_color", style.appearance.token("on_accent"))
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	initial.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	badge.add_child(initial)
	row.add_child(badge)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	name_label = style.label(_my_name(), 15)
	text.add_child(name_label)
	status_choice = OptionButton.new()
	for state in ["Online", "Away", "Invisible"]:
		status_choice.add_item(state)
	status_choice.item_selected.connect(func(index): desktop.set_status(["online", "away", "invisible"][index]))
	text.add_child(status_choice)
	return card


## The "Messenger" (friends) and "Chat Rooms" tab buttons.
func _tabs() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", style.px(2))
	friends_tab = Button.new()
	friends_tab.text = "Messenger"
	friends_tab.pressed.connect(func(): _select_tab(SHOW_FRIENDS))
	rooms_tab = Button.new()
	rooms_tab.text = "Chat Rooms"
	rooms_tab.pressed.connect(func(): _select_tab(SHOW_ROOMS))
	for tab in [friends_tab, rooms_tab]:
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_color_override("font_color", style.text_color())
		tab.add_theme_font_size_override("font_size", style.px(12))
		row.add_child(tab)
	return row


## Quick buttons: add friends, message the selected friend, show rooms, open your profile.
func _toolbar() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", style.px(10))
	row.add_child(_tool("＋", "Add", func(): app.show_friends()))
	row.add_child(_tool("✉", "IM", _open_selected_friend))
	row.add_child(_tool("☰", "Chat", func(): _select_tab(SHOW_ROOMS)))
	row.add_child(_tool("◉", "Profile", func(): app.show_profile()))
	return row


## One toolbar button with its caption underneath.
func _tool(icon: String, caption: String, action: Callable) -> VBoxContainer:
	var column := VBoxContainer.new()
	var button := Button.new()
	button.text = icon
	button.flat = true
	button.custom_minimum_size = Vector2(style.px(40), style.px(32))
	button.add_theme_font_size_override("font_size", style.px(20))
	button.add_theme_color_override("font_color", style.highlight_color())
	button.pressed.connect(action)
	column.add_child(button)
	var label: Label = style.label(caption, 11, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(label)
	return column


## An empty, themed list that grows to fill the window.
func _make_list() -> ItemList:
	var list := ItemList.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.allow_reselect = true
	style.style_list(list)
	return list


## Shows the friends list or the rooms list (with the create-room row) and highlights its tab.
## Opening the rooms tab asks the server for a fresh room list.
func _select_tab(tab: int) -> void:
	_tab = tab
	friends_list.visible = tab == SHOW_FRIENDS
	rooms_list.visible = tab == SHOW_ROOMS
	new_room_row.visible = tab == SHOW_ROOMS
	friends_tab.add_theme_stylebox_override("normal", style.tab_style(tab == SHOW_FRIENDS))
	rooms_tab.add_theme_stylebox_override("normal", style.tab_style(tab == SHOW_ROOMS))
	if tab == SHOW_ROOMS:
		desktop.refresh_rooms()


## Redraws the friends list. With the presence module on, friends are grouped into ONLINE and
## OFFLINE; with it off there is one FRIENDS group and everyone counts as available.
func _fill_friends() -> void:
	friends_list.clear()
	_friend_names.clear()
	var tracked: bool = app.module_manager.get_state("presence") == "enabled"
	var unread := _unread_by_name()
	var online: Array = []
	var offline: Array = []
	for name in app.social.friends:
		var state := str(app.social.presence.get(name, {}).get("state", "offline")) if tracked else "online"
		(offline if state == "offline" else online).append([str(name), state])
	if tracked:
		_add_group("ONLINE (%d)" % online.size(), online, unread)
		if show_offline:
			_add_group("OFFLINE (%d)" % offline.size(), offline, unread)
	else:
		_add_group("FRIENDS (%d)" % online.size(), online, unread)
	if app.social.friends.is_empty():
		friends_list.add_item("No friends yet. Tap ＋ Add.", null, false)
		_friend_names.append("")


## Adds a heading and then the people sorted by name, with a status dot, "(N new)" for unread
## messages and "– Away" where it applies. Names with unread messages are highlighted.
func _add_group(title: String, people: Array, unread: Dictionary) -> void:
	friends_list.add_item(title, null, false)
	friends_list.set_item_custom_fg_color(friends_list.item_count - 1, style.muted_color())
	_friend_names.append("")
	people.sort_custom(func(a, b): return a[0].to_lower() < b[0].to_lower())
	for person in people:
		var name: String = person[0]
		var waiting := int(unread.get(name, 0))
		var label := "%s%s" % [name, "  (%d new)" % waiting if waiting > 0 else ""]
		if person[1] == "away":
			label += "  – Away"
		var dot := "unread" if waiting > 0 else str(person[1])
		friends_list.add_item(label, style.status_dot(dot))
		friends_list.set_item_custom_fg_color(friends_list.item_count - 1, style.highlight_color() if waiting > 0 else (style.text_color() if person[1] != "offline" else style.muted_color()))
		_friend_names.append(name)


## Unread message counts keyed by friend name, from the latest conversation list.
## Rows or peers that are not dictionaries are skipped.
func _unread_by_name() -> Dictionary:
	var counts := {}
	for row in app.social.conversations:
		if typeof(row) != TYPE_DICTIONARY or typeof(row.get("peer")) != TYPE_DICTIONARY:
			continue
		counts[str(row["peer"].get("username", ""))] = int(row.get("unread", 0))
	return counts


## Redraws the rooms list: official rooms first, then player rooms, with member counts.
## A green dot marks a room the player is currently in.
func _fill_rooms() -> void:
	rooms_list.clear()
	_room_ids.clear()
	var official: Array = desktop.rooms.filter(func(room): return room.get("official", false))
	var player: Array = desktop.rooms.filter(func(room): return not room.get("official", false))
	_add_rooms("OFFICIAL ROOMS", official)
	_add_rooms("PLAYER ROOMS", player)
	if desktop.rooms.is_empty():
		rooms_list.add_item("Rooms are not available right now.", null, false)
		_room_ids.append("")


## Adds a heading and its rooms; nothing is added when there are no rooms.
func _add_rooms(title: String, rooms: Array) -> void:
	if rooms.is_empty():
		return
	rooms_list.add_item(title, null, false)
	rooms_list.set_item_custom_fg_color(rooms_list.item_count - 1, style.muted_color())
	_room_ids.append("")
	for room in rooms:
		var joined: bool = typeof(room.get("joined")) == TYPE_BOOL and room["joined"]
		rooms_list.add_item("%s  (%d)" % [room.get("name", ""), int(room.get("members", 0))], style.status_dot("online" if joined else "offline"))
		_room_ids.append(str(room.get("id", "")))


## Opens a chat for the friend on this row. Headings and placeholder rows do nothing.
func _open_friend(index: int) -> void:
	if index < _friend_names.size() and _friend_names[index] != "":
		desktop.open_chat(_friend_names[index])


## The toolbar's IM button: opens a chat with the selected friend, or asks to choose one.
func _open_selected_friend() -> void:
	var picked := friends_list.get_selected_items()
	if picked.is_empty():
		notify("Choose a friend first.")
		_select_tab(SHOW_FRIENDS)
		return
	_open_friend(picked[0])


## Joins and opens the room on this row. Headings and placeholder rows do nothing.
func _open_room(index: int) -> void:
	if index < _room_ids.size() and _room_ids[index] != "":
		desktop.open_room(_room_ids[index])


## Asks the server to create a room with the typed name. The server checks the name and the limits.
func _create_room() -> void:
	var name := new_room_name.text.strip_edges()
	if name != "":
		app.remote_auth.create_room(name)
		new_room_name.clear()
