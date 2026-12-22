extends RefCounted
## Guild chat, a part of the guild module: a line typed by a member goes to every member online.
## Nothing is stored; lines are only passed on.
##   client: {"op":"chat","text"}            on the guild channel
##   server: {"op":"chat","from","rank","text"} to every online member, the sender included
## Refusals (through the guild's deny): "no_guild", "text", "busy" (more than one line a second).

const MAX_TEXT := 160
const MIN_LINE_MS := 1000

var _guild
var _id := ""
## Peer id -> when its last line went out (msec).
var _last_line: Dictionary = {}


func module_start(context: Dictionary) -> Variant:
	_guild = context["services"].get_service("guild.core")
	if _guild == null:
		return "the guild module is not running"
	_id = str(context["id"])
	_guild.call("add_part", _id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	_last_line.clear()
	if _guild != null:
		_guild.call("remove_part", _id)


func guild_op(peer_id: int, message: Dictionary) -> bool:
	if message.get("op", "") != "chat":
		return false
	var me: Dictionary = _guild.member(peer_id)
	if str(me.get("guild", "")).is_empty():
		_guild.deny(peer_id, "no_guild")
		return true
	var text: Variant = _guild.clean_text(message.get("text"), MAX_TEXT)
	if text == null or str(text).is_empty():
		_guild.deny(peer_id, "text")
		return true
	var now := Time.get_ticks_msec()
	if now - int(_last_line.get(peer_id, -MIN_LINE_MS)) < MIN_LINE_MS:
		_guild.deny(peer_id, "busy")
		return true
	_last_line[peer_id] = now
	var line := {"op": "chat", "from": me["name"], "rank": me["rank"], "text": text}
	for other: int in _guild.online_members(me["guild"]):
		_guild.send_to(other, line)
	return true


func guild_left(peer_id: int) -> void:
	_last_line.erase(peer_id)
