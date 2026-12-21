extends RefCounted
## World network, client side. While the player is in the game and signed in, it joins
## the server's shared world so players see each other move in real time.
##
## Steps: ask the server where the world is (GET /v1/world/endpoint), use the character picked
## on character select (or, if none was picked, the account's newest of the chosen class), connect
## over UDP (DTLS-encrypted when the server says so), sign in with the session token,
## then join with that character. From then on it reports the local player's position
## about 15 times a second, draws the other players from the server's snapshots and obeys
## the server's corrections. The server's welcome puts the player where it last left.
##
## Without this module, without the server module, or when the server cannot be reached,
## the world simply stays single-player; the HUD line says which.
##
## Called by the app every frame through the generic hook app_tick(delta, app).

const WorldLink := preload("res://modules/world-network/world_link.gd")
const RemoteAvatar := preload("res://modules/world-network/remote_avatar.gd")
const ScreenIds := preload("res://scripts/screens/screen_ids.gd")

const CHANNEL := "world"
const SEND_SECONDS := 1.0 / 15.0
## A position is resent at least this often even when standing still, so the server
## knows the player is there.
const KEEPALIVE_SECONDS := 1.0
const RETRY_SECONDS := 5.0
const UNAVAILABLE_RETRY_SECONDS := 60.0
const DEFAULT_CHARACTER_NAME := "Survivor"

## idle (not playing), endpoint, characters, connecting, online, offline
var phase := "idle"
var status_text := ""
var character_name := ""

var _app
var _link := WorldLink.new()
var _endpoint: Dictionary = {}
var _created := false
var _joined := false
var _my_id := -1
## id -> {"name", "class", "node": RemoteAvatar or null}
var _others: Dictionary = {}
var _since_send := 0.0
var _since_keepalive := 0.0
var _last_sent := Vector3.INF
var _last_yaw := 0.0
var _retry_in := 0.0
var _label: Label
## channel -> Callable(message) for other modules' channels on the same connection.
var _listeners: Dictionary = {}
## Goes up by one every time the server welcomes the player into the world, so other
## modules know to join their own channels again after a reconnect.
var session := 0


# --- for other modules (for example combat) --------------------------------------

## Delivers every message of `channel` to `handler`. One handler per channel.
func listen(channel: String, handler: Callable) -> void:
	_listeners[channel] = handler


func unlisten(channel: String) -> void:
	_listeners.erase(channel)


## True while the player is in the shared world.
func is_online() -> bool:
	return phase == "online"


## This player's id in the world (the same on every channel), or -1.
func my_id() -> int:
	return _my_id


## Where another player is drawn, or null when it is unknown or out of range.
func position_of_other(id: int) -> Variant:
	var node = _others.get(id, {}).get("node")
	return node.global_position if node != null and is_instance_valid(node) and node.visible else null


## Sends on another module's channel while online. False when not online.
func send(channel: String, message: Dictionary, reliable := true) -> bool:
	if phase != "online" or channel == CHANNEL:
		return false
	_link.send(channel, message, reliable)
	return true


func module_enable(_manager) -> bool:
	return true


func module_disable(_manager) -> bool:
	_stop()
	return true


## The generic per-frame hook. Joins while in the game, leaves when the player leaves it.
func app_tick(delta: float, app) -> void:
	if _app != app:
		_attach(app)
	var playing: bool = app.screen == ScreenIds.Screen.GAME and not str(app.remote_auth.session_token).is_empty()
	if not playing:
		if phase != "idle":
			_stop()
		return
	match phase:
		"idle":
			_begin()
		"offline":
			_retry_in -= delta
			if _retry_in <= 0.0:
				_begin()
		"connecting", "online":
			_pump(delta)
	_show_status()


func _attach(app) -> void:
	_app = app
	app.remote_auth.completed.connect(_on_reply)
	app.player.fell_out.connect(_on_fell_out)


func _begin() -> void:
	phase = "endpoint"
	status_text = "Connecting to the world..."
	_app.remote_auth.request_json("/v1/world/endpoint", {}, true, HTTPClient.METHOD_GET)


func _on_reply(result: Dictionary) -> void:
	var path := str(result.get("path", ""))
	if path == "/v1/world/endpoint" and phase == "endpoint":
		if not result.get("ok", false) or not result.get("available", false):
			_offline("Online play is not available on this server.", UNAVAILABLE_RETRY_SECONDS)
			return
		_endpoint = result
		_created = false
		# The character picked on character select; older flows without one pick by class.
		var chosen: Variant = _app.get("selected_character")
		if chosen is String and not chosen.is_empty():
			character_name = chosen
			_connect()
			return
		phase = "characters"
		_app.remote_auth.list_characters()
	elif path == "/v1/characters" and phase == "characters":
		if not result.get("ok", false):
			_offline(str(result.get("message", "Could not load your characters.")), RETRY_SECONDS)
			return
		character_name = _pick(result.get("characters", []))
		if not character_name.is_empty():
			_connect()
		elif not _created:
			# Until character creation is its own module, the first visit makes one.
			_created = true
			_app.remote_auth.create_character(_new_character_name(), str(_app.selected_class))
		else:
			_offline("Could not create a character.", UNAVAILABLE_RETRY_SECONDS)


## The newest character of the chosen class, or "".
func _pick(characters: Variant) -> String:
	if typeof(characters) != TYPE_ARRAY:
		return ""
	var found := ""
	for character in characters:
		if character is Dictionary and str(character.get("class", "")) == str(_app.selected_class):
			found = str(character.get("name", ""))
	return found


func _new_character_name() -> String:
	var display := str(_app.social.profile.get("display_name", "")).strip_edges()
	return display.substr(0, 24) if not display.is_empty() else DEFAULT_CHARACTER_NAME


func _connect() -> void:
	var url := str(_app.remote_auth.api_url)
	var host := url.get_slice("://", 1).get_slice("/", 0)
	if host.begins_with("["):
		host = host.get_slice("]", 0).trim_prefix("[")
	else:
		host = host.get_slice(":", 0)
	var address := host if host.is_valid_ip_address() else IP.resolve_hostname(host)
	if address.is_empty():
		_offline("Could not find the world server.", RETRY_SECONDS)
		return
	var tls: TLSOptions = _tls_options() if bool(_endpoint.get("secure", false)) else null
	_joined = false
	if not _link.open(address, host, int(_endpoint.get("port", 0)), str(_app.remote_auth.session_token), tls):
		_offline(_link.close_reason, RETRY_SECONDS)
		return
	phase = "connecting"


## The same trust as HTTPS: the system's authorities, or the server's own authority
## certificate at ironclad/tls_ca_path when one is installed.
func _tls_options() -> TLSOptions:
	var ca_path := str(ProjectSettings.get_setting("ironclad/tls_ca_path", "user://ironclad_server_ca.crt"))
	if FileAccess.file_exists(ca_path):
		var authority := X509Certificate.new()
		if authority.load(ca_path) == OK:
			return TLSOptions.client(authority)
	return TLSOptions.client()


func _pump(delta: float) -> void:
	for message in _link.poll():
		var channel := str(message.get("ch", ""))
		if channel == CHANNEL:
			_world_message(message)
		elif _listeners.has(channel) and _listeners[channel].is_valid():
			_listeners[channel].call(message)
	if _link.state == "ready" and not _joined:
		_joined = true
		_link.send(CHANNEL, {"op": "join", "character": character_name})
	if _link.state == "closed":
		var reason := _link.close_reason
		_clear_others()
		_offline(reason, UNAVAILABLE_RETRY_SECONDS if reason.contains("Sign in again") else RETRY_SECONDS)
		return
	if phase == "online":
		_send_position(delta)


func _world_message(message: Dictionary) -> void:
	match message.get("op", ""):
		"welcome":
			_my_id = int(message.get("id", -1))
			var start: Variant = _vector(message.get("p"))
			if start != null:
				_app.player.teleport(start)
			_clear_others()
			for card in message.get("players", []):
				_add_other(card)
			phase = "online"
			session += 1
			_last_sent = Vector3.INF
		"add":
			_add_other(message)
		"remove":
			var entry: Dictionary = _others.get(int(message.get("id", -1)), {})
			if entry.get("node") != null:
				entry["node"].queue_free()
			_others.erase(int(message.get("id", -1)))
		"correct":
			var where: Variant = _vector(message.get("p"))
			if where != null:
				_app.player.teleport(where)
				_last_sent = where
		"snap":
			_apply_snapshot(message.get("players", []))


func _add_other(card: Variant) -> void:
	if not card is Dictionary:
		return
	var id := int(card.get("id", -1))
	if id < 0 or id == _my_id:
		return
	_others[id] = {"name": str(card.get("name", "")).substr(0, 24), "class": str(card.get("class", "")).substr(0, 32), "node": null}


## Places everyone in the snapshot; players not in it are out of range and hidden.
func _apply_snapshot(players: Variant) -> void:
	if typeof(players) != TYPE_ARRAY:
		return
	var seen := {}
	for row in players:
		if not row is Dictionary:
			continue
		var id := int(row.get("id", -1))
		var where: Variant = _vector(row.get("p"))
		if not _others.has(id) or where == null:
			continue
		var entry: Dictionary = _others[id]
		if entry["node"] == null:
			entry["node"] = RemoteAvatar.new(entry["name"], entry["class"], id)
			_app.world_root.add_child(entry["node"])
		entry["node"].visible = true
		entry["node"].set_target(where, float(row.get("y", 0.0)) if typeof(row.get("y")) in [TYPE_INT, TYPE_FLOAT] else 0.0)
		seen[id] = true
	for id in _others:
		if _others[id]["node"] != null and not seen.has(id):
			_others[id]["node"].visible = false


func _send_position(delta: float) -> void:
	_since_send += delta
	_since_keepalive += delta
	if _since_send < SEND_SECONDS:
		return
	_since_send = 0.0
	var here: Vector3 = _app.player.global_position
	var yaw: float = _app.player.facing_yaw
	if here.distance_to(_last_sent) < 0.01 and absf(yaw - _last_yaw) < 0.01 and _since_keepalive < KEEPALIVE_SECONDS:
		return
	_since_keepalive = 0.0
	_last_sent = here
	_last_yaw = yaw
	_link.send(CHANNEL, {"op": "move", "p": [snappedf(here.x, 0.01), snappedf(here.y, 0.01), snappedf(here.z, 0.01)], "y": snappedf(yaw, 0.01)}, false)


## The player fell out of the world and the controller put it back at its local spawn;
## the server must agree, or it would send the player back to the edge it fell from.
func _on_fell_out() -> void:
	if phase == "online":
		_link.send(CHANNEL, {"op": "respawn"})


func _offline(reason: String, retry: float) -> void:
	_link.close()
	phase = "offline"
	status_text = "Single-player: " + reason
	_retry_in = retry


func _stop() -> void:
	_link.close()
	_clear_others()
	phase = "idle"
	_my_id = -1
	if is_instance_valid(_label):
		_label.queue_free()
	_label = null


func _clear_others() -> void:
	for entry in _others.values():
		if entry["node"] != null and is_instance_valid(entry["node"]):
			entry["node"].queue_free()
	_others.clear()


## One line on the HUD saying whether the world is shared and with how many players.
func _show_status() -> void:
	if phase == "online":
		var near := 0
		for entry in _others.values():
			if entry["node"] != null and entry["node"].visible:
				near += 1
		status_text = "Online as %s  •  %d other players nearby" % [character_name, near]
	if not is_instance_valid(_label):
		_label = Label.new()
		_label.name = "WorldNetworkStatus"
		_label.position = Vector2(290, 24)
		_label.add_theme_color_override("font_color", Color("#75e5d5"))
		_label.add_theme_color_override("font_outline_color", Color("#0d2437"))
		_label.add_theme_constant_override("outline_size", 5)
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		## The connection line is kept for tests and tools but not shown on screen.
		_label.visible = false
		_app.ui.add_child(_label)
	_label.text = status_text


static func _vector(value: Variant) -> Variant:
	if typeof(value) != TYPE_ARRAY or value.size() != 3:
		return null
	for item in value:
		if typeof(item) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(item)):
			return null
	return Vector3(float(value[0]), float(value[1]), float(value[2]))
