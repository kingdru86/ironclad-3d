extends "res://modules/messenger/messenger_window.gd"
## A public chat room: the conversation on the left, who is inside on the right.

var room_id := ""
var room_name := ""
var room_owner := ""
var me := ""
var log: RichTextLabel
var members: ItemList
var topic_label: Label
var input: LineEdit
var after := 0
var poll_in := 0.0
var say: Callable
var leave: Callable
var open_chat: Callable
var befriend: Callable
var set_topic: Callable
var kick: Callable
var friends: Array = []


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
	tools.add_child(style.button("LEAVE", func(): leave.call(room_id); close()))


func show_messages(reply: Dictionary) -> void:
	var room: Dictionary = reply.get("room", {})
	room_owner = str(room.get("owner", ""))
	topic_label.text = "Topic: %s" % str(room.get("topic", "")) if str(room.get("topic", "")) != "" else "No topic set."
	for message in reply.get("messages", []):
		_add_line(message)
	after = int(reply.get("newest", after))
	members.clear()
	for name in reply.get("members", []):
		var state := "online"
		members.add_item(str(name), style.status_dot(state))
		members.set_item_metadata(members.item_count - 1, str(name))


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


func _say() -> void:
	var text := input.text.strip_edges()
	if text == "":
		return
	input.clear()
	say.call(room_id, text)
	poll_in = 0.3


func _selected_member() -> String:
	var picked := members.get_selected_items()
	return str(members.get_item_metadata(picked[0])) if not picked.is_empty() else ""


func _open_member(index: int) -> void:
	var name := str(members.get_item_metadata(index))
	if name != me and name in friends:
		open_chat.call(name)


func _befriend_selected() -> void:
	var name := _selected_member()
	if name != "" and name != me:
		befriend.call(name)


func _change_topic() -> void:
	if input.text.strip_edges() != "":
		set_topic.call(room_id, input.text.strip_edges())
		input.clear()
	else:
		topic_label.text = "Type the new topic in the box, then press TOPIC."


func _kick_selected() -> void:
	var name := _selected_member()
	if name != "" and name != me:
		kick.call(room_id, name)
