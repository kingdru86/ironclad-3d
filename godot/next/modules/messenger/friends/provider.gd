extends RefCounted
## Messenger part "friends": the buddy list's view of your friends. It adds the "Messenger"
## tab (friends grouped ONLINE / OFFLINE when the presence module is on), the Add and IM
## toolbar buttons, the Contacts menu, the "Show offline friends" switch, and sending a friend
## request from a chat room. The friend records and their routes (/v1/friends) stay in core;
## this part only shows them, so switching it off loses nothing.

const MessengerHub = preload("res://modules/messenger/provider.gd")
const ID := "messenger-friends"
const TAB_ID := "friends"

var show_offline := true
var friends_list: ItemList
var _friend_names: Array = []
var _desktop


## Joins the messenger. Does nothing when the messenger is off.
func module_enable(_manager) -> bool:
	var hub = MessengerHub.hub()
	if hub != null:
		hub.register(ID, self)
	return true


## Leaves the messenger. The buddy list is rebuilt without the tab.
func module_disable(_manager) -> bool:
	var hub = MessengerHub.hub()
	if hub != null:
		hub.unregister(ID)
	friends_list = null
	_desktop = null
	return true


## Adds the friends tab, the Add and IM buttons, the Contacts menu and the View switch.
## IM is only added when a part can open chats.
func messenger_buddy(buddy, desktop) -> void:
	_desktop = desktop
	show_offline = true
	friends_list = _make_list(buddy.style)
	friends_list.item_activated.connect(_open_friend)
	buddy.add_tab(TAB_ID, "Messenger", friends_list)
	buddy.add_tool("＋", "Add", func(): desktop.app.show_friends())
	if desktop.can_open_chat():
		buddy.add_tool("✉", "IM", _open_selected_friend.bind(buddy))
	buddy.add_menu("Contacts", ["Add or remove friends…", "Blocked players…"], func(_id): desktop.app.show_friends())
	buddy.add_view_switch("Show offline friends", true, func(on: bool):
		show_offline = on
		_fill_friends()
	)
	buddy.on_refresh(_fill_friends)


## Asks for the friend list.
func messenger_refresh(desktop) -> void:
	desktop.app.remote_auth.list_friends()


## A friends or presence reply redraws the buddy list.
func messenger_reply(result: Dictionary, desktop) -> void:
	var path := str(result.get("path", ""))
	if path == "/v1/friends" or path == "/v1/presence/friends":
		desktop.refresh_buddy()


## Sends a friend request and tells the player it was sent. The answer arrives later
## through the friends reply.
func messenger_befriend(name: String, desktop) -> bool:
	desktop.app.remote_auth.send_friend_request(name)
	desktop.buddy_notice("Sending a friend request to %s…" % name)
	return true


## An empty, themed list that grows to fill the window.
func _make_list(style) -> ItemList:
	var list := ItemList.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.allow_reselect = true
	style.style_list(list)
	return list


## Redraws the friends list. With the presence module on, friends are grouped into ONLINE and
## OFFLINE; with it off there is one FRIENDS group and everyone counts as available.
func _fill_friends() -> void:
	if friends_list == null or not is_instance_valid(friends_list) or _desktop == null:
		return
	var app = _desktop.app
	friends_list.clear()
	_friend_names.clear()
	var tracked: bool = app.module_manager.get_state("presence") == "enabled"
	var unread := _unread_by_name(app)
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
	var style = _desktop.style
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
func _unread_by_name(app) -> Dictionary:
	var counts := {}
	for row in app.social.conversations:
		counts[str(row.get("peer", {}).get("username", ""))] = int(row.get("unread", 0))
	return counts


## Opens a chat for the friend on this row. Headings and placeholder rows do nothing.
func _open_friend(index: int) -> void:
	if _desktop != null and index < _friend_names.size() and _friend_names[index] != "":
		_desktop.open_chat(_friend_names[index])


## The toolbar's IM button: opens a chat with the selected friend, or asks to choose one.
func _open_selected_friend(buddy) -> void:
	var picked := friends_list.get_selected_items()
	if picked.is_empty():
		buddy.notify("Choose a friend first.")
		buddy.show_tab(TAB_ID)
		return
	_open_friend(picked[0])
