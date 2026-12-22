extends RefCounted
## Parties (client). Everything comes from the server's party module (`/v1/party/`); this only
## asks and draws. UI slots:
##   "friend.action.party"  {username} -> [[label, Callable], ...]: INVITE TO PARTY / JOIN PARTY
##   "hub.rail.party"       the community's PARTY panel: members, invites, leave, kick, open
##   "hud.party"            the in-game party list (character names, or "Solo expedition")
## While signed in it asks for the party every POLL_SECONDS. Signal `changed` after each answer.

signal changed

const POLL_SECONDS := 15.0

var transport
var party: Variant = null
var invites: Array = []
var joinable: Array = []
var viewer := ""
var message := ""
var _elapsed := POLL_SECONDS


func module_enable(manager) -> bool:
	return manager.register_ui("party", "friend.action.party", friend_actions) \
		and manager.register_ui("party", "hub.rail.party", build_rail) \
		and manager.register_ui("party", "hud.party", build_hud)


func module_disable(_manager) -> bool:
	_disconnect()
	party = null
	invites.clear()
	joinable.clear()
	return true


## Polls while a session exists (hook called by the app every frame).
func app_tick(delta: float, app) -> void:
	var remote = app.get("remote_auth")
	if remote == null or str(remote.get("session_token")).is_empty():
		_elapsed = POLL_SECONDS
		return
	_elapsed += delta
	if _elapsed >= POLL_SECONDS:
		_elapsed = 0.0
		_use(remote, str(app.auth.account.get("username", "")))
		refresh()


func configure(context: Dictionary) -> void:
	_use(context.get("transport"), str(context.get("account", {}).get("username", "")))


func refresh() -> void:
	if transport != null and not str(transport.get("session_token")).is_empty():
		transport.call_module("/v1/party/state", {}, HTTPClient.METHOD_GET)


func invite(username: String) -> void: _send("invite", {"username": username})
func join(username: String) -> void: _send("join", {"username": username})
func answer(party_id: String, accept: bool) -> void: _send("answer", {"party": party_id, "accept": accept})
func leave() -> void: _send("leave", {})
func kick(username: String) -> void: _send("kick", {"username": username})
func set_open(open: bool) -> void: _send("open", {"open": open})


func in_party(username: String) -> bool:
	return party is Dictionary and party.get("members", []).any(func(m): return m is Dictionary and str(m.get("username", "")) == username)


func is_leader() -> bool:
	return party is Dictionary and str(party.get("leader", "")) == viewer


## Actions for a friend's row in the community: invite them, or join their party.
func friend_actions(context: Dictionary) -> Array:
	configure(context)
	var friend := str(context.get("username", ""))
	var actions: Array = []
	if friend.is_empty():
		return actions
	if not in_party(friend):
		actions.append(["Invite to party", func(): invite(friend)])
	if friend in joinable:
		actions.append(["Join party", func(): join(friend)])
	return actions


func build_rail(context: Dictionary) -> Control:
	configure(context)
	var view := preload("res://modules/party/party_view.gd").new()
	view.provider = self
	view.style = context.get("style")
	refresh()
	return view


func build_hud(context: Dictionary) -> Control:
	configure(context)
	var view := preload("res://modules/party/party_view.gd").new()
	view.provider = self
	view.style = context.get("style")
	view.compact = true
	refresh()
	return view


func _send(route: String, body: Dictionary) -> void:
	if transport != null and not str(transport.get("session_token")).is_empty():
		transport.call_module("/v1/party/" + route, body)


func _on_reply(result: Dictionary) -> void:
	if not str(result.get("path", "")).begins_with("/v1/party/"):
		return
	if not result.get("ok", false):
		message = str(result.get("error", result.get("message", "The party service is not available.")))
		changed.emit()
		return
	message = ""
	party = result.get("party") if result.get("party") is Dictionary else null
	invites = result.get("invites", []).filter(func(i): return i is Dictionary) if result.get("invites") is Array else []
	joinable = result.get("joinable", []).map(func(n): return str(n)) if result.get("joinable") is Array else []
	changed.emit()


func _use(next, username: String) -> void:
	viewer = username
	if transport == next:
		return
	_disconnect()
	transport = next
	if transport != null and transport.has_signal("completed"):
		transport.completed.connect(_on_reply)


func _disconnect() -> void:
	if transport != null and is_instance_valid(transport) and transport.completed.is_connected(_on_reply):
		transport.completed.disconnect(_on_reply)
	transport = null
