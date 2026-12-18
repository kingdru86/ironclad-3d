extends RefCounted
## Client side of the messenger. While signed in it refreshes the conversation list
## (for unread counts) and, while a chat is open, that conversation.
## Without this module, or without the server module, Messages falls back to the
## simple local form and nothing breaks.

const LIST_SECONDS := 30.0
const THREAD_SECONDS := 4.0

var _list_elapsed := LIST_SECONDS
var _thread_elapsed := 0.0


## Starts the module. Nothing to prepare except asking for the list at the next tick.
func module_enable(_manager) -> bool:
	_list_elapsed = LIST_SECONDS
	return true


## Stops the module. It keeps no data, so there is nothing to clean up.
func module_disable(_manager) -> bool:
	return true


## Called every frame by the app. `open_peer` is the player whose chat is showing, or "".
func tick(delta: float, transport, open_peer: String) -> void:
	if transport == null or transport.session_token.is_empty():
		_list_elapsed = LIST_SECONDS
		return
	_list_elapsed += delta
	_thread_elapsed += delta
	if _list_elapsed >= LIST_SECONDS:
		_list_elapsed = 0.0
		transport.list_conversations()
	if open_peer != "" and _thread_elapsed >= THREAD_SECONDS:
		_thread_elapsed = 0.0
		transport.open_thread(open_peer)


## Total unread messages from a conversation list reply.
static func unread_total(conversations: Array) -> int:
	var total := 0
	for row in conversations:
		if row is Dictionary:
			total += int(row.get("unread", 0))
	return total
