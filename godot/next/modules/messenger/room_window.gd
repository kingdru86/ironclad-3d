extends "res://modules/messenger/messenger_window.gd"
## A public chat room: the conversation on the left, who is inside on the right.
## The owner (messenger_desktop.gd) polls the server and passes each reply to `show_messages`;
## this window only reports what the player types or clicks through the callables below.

var room_id := ""
var room_name := ""
## Account name of the room's owner, as the server last reported it.
var room_owner := ""
var me := ""
var log: RichTextLabel
var members: ItemList
var topic_label: Label
var input: LineEdit
var after := 0
var poll_in := 0.0
var say: Callable
var open_chat: Callable
var befriend: Callable
var set_topic: Callable
var kick: Callable
var friends: Array = []
var _last_shown_id := 0
var _last_error := ""


## Creates the topic line, log, member list and buttons for the room `id`.
## `own_name` is the player's account name, used to highlight their own lines.
func build(id: String, display_name: String, own_name: String) -> void:
	room_id = id
	room_name = display_name
	me = own_name
	set_heading("Chat Room — %s" % room_name)
	topic_label = style.label("", 12, true)
	topic_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(topic_label)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(split)
	log = RichTextLabel.new()
	log.bbcode_enabled = false
	log.scroll_following = true
	log.selection_enabled = true
	log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log.add_theme_stylebox_override("normal", style.card_style())
	log.add_theme_color_override("default_color", style.text_color())
	split.add_child(log)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = style.px(110)
	split.add_child(side)
	side.add_child(style.label("IN THE ROOM", 11, true))
	members = ItemList.new()
	members.size_flags_vertical = Control.SIZE_EXPAND_FILL
	style.style_list(members)
	members.item_activated.connect(_open_member)
	side.add_child(members)
	side.add_child(style.button("ADD FRIEND", _befriend_selected))
	var row := HBoxContainer.new()
	body.add_child(row)
	input = LineEdit.new()
	input.placeholder_text = "Say something"
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.max_length = 300
	input.text_submitted.connect(func(_text): _say())
	row.add_child(input)
	row.add_child(style.button("SEND", _say))
	var tools := HBoxContainer.new()
	body.add_child(tools)
	tools.add_child(style.button("TOPIC", _change_topic))
	tools.add_child(style.button("REMOVE", _kick_selected))
	# Closing the window is what leaves the room: the owner listens to `closed`.
	tools.add_child(style.button("LEAVE", close))


## Shows one server reply: the topic, any lines not shown yet, and who is inside.
## Lines with an id at or below the last one shown are skipped, so two polls that
## overlap never print a line twice. A line without an id (a local notice) is always shown.
func show_messages(reply: Dictionary) -> void:
	var room: Dictionary = reply.get("room", {}) if typeof(reply.get("room")) == TYPE_DICTIONARY else {}
	room_owner = str(room.get("owner", ""))
	topic_label.text = "Topic: %s" % str(room.get("topic", "")) if str(room.get("topic", "")) != "" else "No topic set."
	var lines: Array = reply.get("messages", []) if typeof(reply.get("messages")) == TYPE_ARRAY else []
	for message in lines:
		if typeof(message) != TYPE_DICTIONARY:
			continue
		if message.has("id"):
			if int(message["id"]) <= _last_shown_id:
				continue
			_last_shown_id = int(message["id"])
		_add_line(message)
	after = int(reply.get("newest", after))
	_show_members(reply.get("members", []) if typeof(reply.get("members")) == TYPE_ARRAY else [])
	_last_error = ""


## Shows why a poll failed (for example after a removal or when the room closed) as one
## system line. The same text is not repeated for every failed poll; it appears again only
## after a successful reply in between.
func show_error(text: String) -> void:
	if text == _last_error:
		return
	_last_error = text
	_add_line({"system": true, "body": text})


## Rebuilds the member list and keeps the same person selected if they are still inside.
func _show_members(names: Array) -> void:
	var selected := _selected_member()
	members.clear()
	for name in names:
		members.add_item(str(name), style.status_dot("online"))
		members.set_item_metadata(members.item_count - 1, str(name))
		if str(name) == selected:
			members.select(members.item_count - 1)


## Appends one line: a system note in italics, a removed message as a placeholder, or "name: text".
func _add_line(message: Dictionary) -> void:
	if message.get("system", false):
		log.push_color(style.muted_color())
		log.push_italics()
		log.add_text(str(message.get("body", "")) + "\n")
		log.pop()
		log.pop()
		return
	var name := str(message.get("from", ""))
	log.push_color(style.highlight_color() if name == me else style.text_color())
	log.push_bold()
	log.add_text(name + ": ")
	log.pop()
	log.pop()
	if message.get("deleted", false):
		log.push_color(style.muted_color())
		log.add_text("(message removed)\n")
		log.pop()
	else:
		log.add_text(str(message.get("body", "")) + "\n")


## Sends the typed text through `say`. The server decides whether it is accepted.
func _say() -> void:
	var text := input.text.strip_edges()
	if text == "":
		return
	input.clear()
	say.call(room_id, text)
	poll_in = 0.3


## The selected member's account name, or "" when nobody is selected.
func _selected_member() -> String:
	var picked := members.get_selected_items()
	return str(members.get_item_metadata(picked[0])) if not picked.is_empty() else ""


## Double-click: opens a private chat, but only with a friend (messages are friends-only).
func _open_member(index: int) -> void:
	var name := str(members.get_item_metadata(index))
	if name != me and name in friends:
		open_chat.call(name)


## Asks the owner to send a friend request to the selected member.
func _befriend_selected() -> void:
	var name := _selected_member()
	if name != "" and name != me:
		befriend.call(name)


## Sends the typed text as the new topic. Only the room owner or a moderator succeeds;
## the server rejects everyone else.
func _change_topic() -> void:
	if input.text.strip_edges() != "":
		set_topic.call(room_id, input.text.strip_edges())
		input.clear()
	else:
		topic_label.text = "Type the new topic in the box, then press TOPIC."


## Asks the server to remove the selected member. Only the room owner or a moderator
## succeeds; the server rejects everyone else.
func _kick_selected() -> void:
	var name := _selected_member()
	if name != "" and name != me:
		kick.call(room_id, name)
