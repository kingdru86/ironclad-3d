extends RefCounted
## Chat rooms part "history": each room keeps its last `history` lines (the chatrooms config,
## 20 to 2000, default 200) and a player who joins sees what was said before they arrived
## (the newest 100 lines on their first read).
## History lives in memory and is lost when the server restarts.
## Without this part a room keeps a short live buffer and a player sees only what is said
## after they join.

const ID := "chatrooms-history"

var _rooms


## Joins the chat rooms. Does nothing when the chatrooms module is off.
func module_start(context: Dictionary) -> Variant:
	_rooms = context["services"].get_service("chatrooms.rooms")
	if _rooms != null:
		_rooms.register_part(ID, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _rooms != null:
		_rooms.unregister_part(ID)
	_rooms = null


## How many lines each room keeps: the configured history length.
func chatrooms_history() -> int:
	return _rooms.history if _rooms != null else 0
