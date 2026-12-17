extends RefCounted
## Client side of friend presence. While signed in it tells the server this player
## is online (or away / invisible) every so often and asks which friends are.
## Without this module, or without the server module, friends simply show as offline.

const HEARTBEAT_SECONDS := 45.0
const STATES := ["online", "away", "invisible"]

var state := "online"
var _elapsed := HEARTBEAT_SECONDS
var _transport = null


func module_enable(_manager) -> bool:
	_elapsed = HEARTBEAT_SECONDS
	return true


func module_disable(_manager) -> bool:
	_transport = null
	return true


## Chooses what friends see. Takes effect with the next heartbeat.
func set_state(value: String) -> bool:
	if value not in STATES:
		return false
	state = value
	_elapsed = HEARTBEAT_SECONDS
	return true


## Called every frame by the app while signed in; `transport` is the remote auth service.
func tick(delta: float, transport) -> void:
	if transport == null or transport.session_token.is_empty():
		_elapsed = HEARTBEAT_SECONDS
		return
	_elapsed += delta
	if _elapsed < HEARTBEAT_SECONDS:
		return
	_elapsed = 0.0
	transport.send_presence(state)
	transport.list_presence()


## Turns the server's reply into the social service's presence table.
static func apply(reply: Dictionary, social) -> void:
	for friend in social.friends:
		social.presence[friend] = {"state": "offline", "game": ""}
	for entry in reply.get("friends", []):
		if entry is Dictionary and str(entry.get("username", "")) in social.friends:
			social.presence[str(entry.username)] = {"state": str(entry.get("state", "online")), "game": ""}
