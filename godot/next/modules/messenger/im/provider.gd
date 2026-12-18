extends RefCounted
## Messenger part "im": one-to-one messages. It owns the private chat windows, the unread
## count on the launcher, opening a window by itself when a friend writes ("Pop up new
## messages" in the View menu), and keeping the built-in Messages page up to date.
## Blocking is done by the server; a blocked player's message is refused there.
## Without this part there are no chat windows; double-clicking a friend does nothing.

const MessengerHub = preload("res://modules/messenger/provider.gd")
const ChatWindow = preload("res://modules/messenger/im/chat_window.gd")
const ID := "messenger-im"

const CHAT_SECONDS := 3.0
## At most this many chat windows open by themselves for one list refresh, so a player
## returning to many unread chats is not buried in windows.
const MAX_AUTO_POPUPS := 3
## The built-in Messages page: how often the conversation list (for unread counts) and the
## open conversation are reloaded.
const PAGE_LIST_SECONDS := 30.0
const PAGE_THREAD_SECONDS := 4.0

var chats := {}  ## friend name -> chat window
var pop_up_messages := true
var _known_unread := {}
var _page_list_elapsed := PAGE_LIST_SECONDS
var _page_thread_elapsed := 0.0
## The desktop, known from the first refresh; used to clear the launcher count when switched off.
var _desktop


## Joins the messenger. Does nothing when the messenger is off.
func module_enable(_manager) -> bool:
	_page_list_elapsed = PAGE_LIST_SECONDS
	var hub = MessengerHub.hub()
	if hub != null:
		hub.register(ID, self)
	return true


## Leaves the messenger and frees the chat windows. The launcher goes back to its plain label.
func module_disable(_manager) -> bool:
	_free_windows()
	if _desktop != null and is_instance_valid(_desktop):
		_desktop.set_unread(0)
	_desktop = null
	var hub = MessengerHub.hub()
	if hub != null:
		hub.unregister(ID)
	return true


## The View menu's "Pop up new messages" switch. It starts on each time the buddy list is built.
func messenger_buddy(buddy, _owner) -> void:
	pop_up_messages = true
	buddy.add_view_switch("Pop up new messages", true, func(on: bool): pop_up_messages = on)


## Asks for the conversation list (unread counts).
func messenger_refresh(desktop) -> void:
	_desktop = desktop
	desktop.app.remote_auth.list_conversations()


## Reloads each visible chat window every CHAT_SECONDS.
func messenger_poll(delta: float, desktop) -> void:
	for friend in chats:
		var window = chats[friend]
		window.poll_in -= delta
		if window.poll_in <= 0.0 and window.visible:
			window.poll_in = CHAT_SECONDS
			desktop.app.remote_auth.open_thread(friend)


## Handles the message replies: a thread, the conversation list and a refused message.
func messenger_reply(result: Dictionary, desktop) -> void:
	var path := str(result.get("path", ""))
	if path.begins_with("/v1/messages/thread"):
		_on_thread(result, desktop)
	elif path == "/v1/messages/conversations" and result.get("ok", false):
		_on_conversations(result, desktop)
	elif path == "/v1/messages/send" and not result.get("ok", false):
		messenger_chat_notice(str(result.get("message", "That message was not sent.")), desktop)


## The session ended: frees every chat window without telling the server.
func messenger_close(_owner) -> void:
	_free_windows()


## Opens (or brings forward) the private chat window for `friend` and loads the conversation.
func messenger_open_chat(friend: String, desktop) -> bool:
	if chats.has(friend) and is_instance_valid(chats[friend]):
		chats[friend].show()
		chats[friend].grab_focus()
		return true
	var window = desktop.add_window(ChatWindow.new(), Vector2i(340, 440))
	window.build(friend)
	window.send_message = func(peer, text): desktop.app.remote_auth.send_chat_message(peer, text)
	desktop.add_chat_tools(window)
	window.tools.visible = window.tools.get_child_count() > 0
	window.closed.connect(func(_w): chats.erase(friend))
	chats[friend] = window
	window.show()
	desktop.app.remote_auth.open_thread(friend)
	return true


## Shows a line of status text in every open chat window. A reply does not say which window
## asked, so every window shows it.
func messenger_chat_notice(text: String, _owner) -> void:
	for window in chats.values():
		if is_instance_valid(window):
			window.show_notice(text)


## The built-in Messages page: while signed in, reloads the conversation list (for unread
## counts) and, while a chat is open there, that conversation.
func messenger_page_tick(delta: float, transport, open_peer: String) -> void:
	if transport == null or transport.session_token.is_empty():
		_page_list_elapsed = PAGE_LIST_SECONDS
		return
	_page_list_elapsed += delta
	_page_thread_elapsed += delta
	if _page_list_elapsed >= PAGE_LIST_SECONDS:
		_page_list_elapsed = 0.0
		transport.list_conversations()
	if open_peer != "" and _page_thread_elapsed >= PAGE_THREAD_SECONDS:
		_page_thread_elapsed = 0.0
		transport.open_thread(open_peer)


## Total unread messages from a conversation list reply.
static func unread_total(conversations: Array) -> int:
	var total := 0
	for row in conversations:
		if row is Dictionary:
			total += int(row.get("unread", 0))
	return total


## Shows a thread reply in the window of the player it belongs to, if that window is open.
func _on_thread(result: Dictionary, desktop) -> void:
	var peer := str(desktop.dict_of(result.get("peer")).get("username", ""))
	if result.get("ok", false) and chats.has(peer):
		chats[peer].show_thread(desktop.array_of(result.get("messages")))
		chats[peer].show_notice("")


## Handles the conversation list: opens a chat window for friends with new unread messages
## (when the buddy list is open and "Pop up new messages" is on, at most MAX_AUTO_POPUPS at a
## time), redraws the buddy list and shows the total unread count on the launcher.
func _on_conversations(result: Dictionary, desktop) -> void:
	var popped := 0
	for row in desktop.array_of(result.get("conversations")):
		var peer := str(desktop.dict_of(desktop.dict_of(row).get("peer")).get("username", ""))
		var unread := int(desktop.dict_of(row).get("unread", 0))
		var may_pop: bool = desktop.buddy != null and is_instance_valid(desktop.buddy) and pop_up_messages
		if peer != "" and unread > int(_known_unread.get(peer, 0)) and may_pop and not chats.has(peer) and popped < MAX_AUTO_POPUPS:
			messenger_open_chat(peer, desktop)
			popped += 1
		_known_unread[peer] = unread
	desktop.refresh_buddy()
	desktop.set_unread(int(result.get("unread", 0)))


func _free_windows() -> void:
	for window in chats.values():
		if is_instance_valid(window):
			window.queue_free()
	chats.clear()
