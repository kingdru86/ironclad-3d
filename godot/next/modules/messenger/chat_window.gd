extends "res://modules/messenger/messenger_window.gd"
## A private conversation with one friend, in its own window.
## The owner (messenger_desktop.gd) polls the server, passes the messages to `show_thread`
## and supplies `send_message` and `report_message`. This window never talks to the server itself.

var peer := ""
var log: RichTextLabel
var input: LineEdit
var notice: Label
var _messages: Array = []
var _signature := ""
var poll_in := 0.0
var send_message: Callable
var report_message: Callable
## What the reporter can pick as the reason. The chosen text is saved with the report.
const REPORT_REASONS := ["Harassment", "Spam", "Scam or phishing", "Inappropriate content", "Other"]
var _reason_picker: OptionButton


## Creates the log, the text box and the buttons for a conversation with `friend`.
func build(friend: String) -> void:
	peer = friend
	set_heading("%s — Instant Message" % peer)
	log = RichTextLabel.new()
	log.bbcode_enabled = false
	log.scroll_following = true
	log.selection_enabled = true
	log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log.add_theme_stylebox_override("normal", style.card_style())
	log.add_theme_color_override("default_color", style.text_color())
	body.add_child(log)
	notice = style.label("", 12, true)
	body.add_child(notice)
	var row := HBoxContainer.new()
	body.add_child(row)
	input = LineEdit.new()
	input.placeholder_text = "Type a message"
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.max_length = 1000
	input.text_submitted.connect(func(_text): _send())
	row.add_child(input)
	row.add_child(style.button("SEND", _send))
	var tools := HBoxContainer.new()
	body.add_child(tools)
	_reason_picker = OptionButton.new()
	for reason in REPORT_REASONS:
		_reason_picker.add_item(reason)
	tools.add_child(_reason_picker)
	tools.add_child(style.button("REPORT LAST", _report_last))
	input.grab_focus.call_deferred()


## Redraws the log from the server's messages. Does nothing when the newest message and
## the message count are unchanged, so a poll does not reset scrolling or a text selection.
## Entries that are not dictionaries are dropped first.
func show_thread(messages: Array) -> void:
	messages = messages.filter(func(entry): return typeof(entry) == TYPE_DICTIONARY)
	var signature := "%d:%s" % [messages.size(), str(messages.back().get("id", 0)) + str(messages.back().get("deleted", false)) if not messages.is_empty() else ""]
	_messages = messages
	if signature == _signature:
		return
	_signature = signature
	log.clear()
	if messages.is_empty():
		log.push_color(style.muted_color())
		log.add_text("No messages yet. Say hello!")
		log.pop()
	for message in messages:
		_add_line(message)


## Shows one line of status text under the log; an empty string clears it.
func show_notice(text: String) -> void:
	notice.text = text


## Appends one message with its time (UTC), who wrote it, and the text as plain text.
func _add_line(message: Dictionary) -> void:
	var mine: bool = typeof(message.get("mine")) == TYPE_BOOL and message["mine"]
	var stamp := Time.get_datetime_dict_from_unix_time(int(message.get("at", 0)))
	log.push_color(style.muted_color())
	log.add_text("[%02d:%02d UTC] " % [stamp.hour, stamp.minute])
	log.pop()
	log.push_color(style.highlight_color() if mine else style.text_color())
	log.push_bold()
	log.add_text("You: " if mine else peer + ": ")
	log.pop()
	log.pop()
	if message.get("deleted", false):
		log.push_color(style.muted_color())
		log.add_text("(message deleted)\n")
		log.pop()
	else:
		log.add_text(str(message.get("body", "")) + "\n")


## Sends the typed text through `send_message`. The server decides whether it is accepted.
func _send() -> void:
	var text := input.text.strip_edges()
	if text == "":
		return
	input.clear()
	send_message.call(peer, text)
	poll_in = 0.3


## Asks the owner to report the newest message from the other player that still exists, with
## the reason chosen in the picker.
## The result of the report arrives later through the owner, which shows it as a notice.
func _report_last() -> void:
	for index in range(_messages.size() - 1, -1, -1):
		var message: Dictionary = _messages[index]
		if not message.get("mine", false) and not message.get("deleted", false):
			report_message.call(peer, int(message.get("id", 0)), REPORT_REASONS[_reason_picker.selected])
			show_notice("Sending report…")
			return
	show_notice("There is no message from %s to report." % peer)
