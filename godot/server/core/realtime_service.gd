extends RefCounted
## Realtime channel: one UDP endpoint (ENet) for fast, frequent messages such as
## movement. Registered for modules as the core service "core.realtime".
##
## The core owns the transport, sign-in and abuse limits; modules own what every
## message means. Nothing here knows about worlds, players or positions.
##
## Encryption: with TLS_CERT/TLS_KEY loaded the endpoint uses DTLS (TLS for UDP) with
## the same certificate as HTTPS. Without them it stays off unless REALTIME_ALLOW_PLAIN=1,
## because session tokens would otherwise cross the network in the clear.
##
## Wire format: each packet is one UTF-8 JSON object of at most MAX_PACKET_BYTES.
##   {"ch": "<channel>", "op": "<operation>", ...}
## Channel "core" is reserved:
##   client -> {"ch":"core","op":"auth","token":"<64 hex>","v":PROTOCOL}   (must be first)
##   server -> {"ch":"core","op":"ready","channels":[...]}                 (signed in)
##   server -> {"ch":"core","op":"denied"|"refused"|"closed","reason":"...", "channel"?}
## The first message a peer sends to a module channel is offered to that module's
## realtime_join; only after it accepts are later messages passed on.
##
## Module handler methods (all optional):
##   realtime_join(peer_id, user, message) -> true or a reason String
##   realtime_message(peer_id, user, message)
##   realtime_leave(peer_id, user)            (left, disconnected, signed out or module stopped)
##   realtime_tick(delta)                     (every server frame while registered)

const PROTOCOL := 1
const MAX_PACKET_BYTES := 1024
const AUTH_TIMEOUT_SECONDS := 5.0
## A signed-in peer's session is checked again this often; a revoked session is dropped.
const RECHECK_SECONDS := 30.0
## Messages a peer may send per second. Above it they are dropped; at 3x it is disconnected.
const MESSAGES_PER_SECOND := 60
const AUTH_ATTEMPTS_PER_MINUTE := 20
const CHANNEL_RELIABLE := 0
const CHANNEL_UNRELIABLE := 1
const CHANNEL_PATTERN := "^[a-z][a-z0-9-]{0,31}$"

var _ctx
var _host: ENetConnection
var _port := 0
var _secure := false
## peer object -> {"id", "user", "token", "since", "checked", "count", "window", "joined": {channel: true}, "address"}
var _peers: Dictionary = {}
var _by_id: Dictionary = {}
var _next_id := 1
## channel -> {"owner": module id, "handler": Object}
var _channels: Dictionary = {}
var _channel_pattern := RegEx.create_from_string(CHANNEL_PATTERN)


func _init(context) -> void:
	_ctx = context


## Opens the endpoint. `port` 0 leaves realtime off (returns true). Returns false only
## when the port was asked for but could not be opened, so the server stops loudly.
func start(port: int, tls_options: TLSOptions, allow_plain: bool, max_peers := 256, bind_address := "*") -> bool:
	if port <= 0:
		return true
	if tls_options == null and not allow_plain:
		push_warning("Realtime is off: REALTIME_PORT needs TLS_CERT and TLS_KEY, or REALTIME_ALLOW_PLAIN=1 for an unencrypted test setup.")
		return true
	_host = ENetConnection.new()
	if _host.create_host_bound(bind_address, port, clampi(max_peers, 1, 4095), 2) != OK:
		push_error("Could not open the realtime UDP port %d." % port)
		_host = null
		return false
	if tls_options != null:
		if _host.dtls_server_setup(tls_options) != OK:
			push_error("Could not enable DTLS on the realtime port.")
			_host.destroy()
			_host = null
			return false
		_secure = true
	_port = _host.get_local_port()
	return true


func stop() -> void:
	for peer in _peers.keys():
		_drop(peer, "The server is shutting down.")
	if _host != null:
		_host.flush()
		_host.destroy()
	_host = null
	_port = 0


## The UDP port in use, or 0 when realtime is off.
func port() -> int:
	return _port


## True when traffic is encrypted with DTLS.
func is_secure() -> bool:
	return _secure


## Lets a module own `channel`. False when the name is invalid, reserved or taken.
func register_channel(owner: String, channel: String, handler: Object) -> bool:
	if channel == "core" or _channel_pattern.search(channel) == null or _channels.has(channel) or handler == null:
		return false
	_channels[channel] = {"owner": owner, "handler": handler}
	return true


## Removes a channel; every peer in it gets realtime_leave first.
func unregister_channel(channel: String) -> void:
	if not _channels.has(channel):
		return
	for peer in _peers:
		var state: Dictionary = _peers[peer]
		if state["joined"].has(channel):
			state["joined"].erase(channel)
			_call(channel, "realtime_leave", [state["id"], state["user"]])
	_channels.erase(channel)


## Sends one message to a peer on `channel`. Unreliable messages may be lost or skipped
## but never arrive out of order; use them for state that is resent anyway.
func send(peer_id: int, channel: String, message: Dictionary, reliable := true) -> bool:
	var peer: ENetPacketPeer = _by_id.get(peer_id)
	if peer == null:
		return false
	var packet := message.duplicate()
	packet["ch"] = channel
	if reliable:
		return peer.send(CHANNEL_RELIABLE, JSON.stringify(packet).to_utf8_buffer(), ENetPacketPeer.FLAG_RELIABLE) == OK
	# Flags 0: unreliable but sequenced, so an older update never replaces a newer one.
	return peer.send(CHANNEL_UNRELIABLE, JSON.stringify(packet).to_utf8_buffer(), 0) == OK


## Disconnects a peer, telling it why. Modules use this to replace a duplicate sign-in.
func disconnect_peer(peer_id: int, reason: String) -> void:
	var peer: ENetPacketPeer = _by_id.get(peer_id)
	if peer != null:
		_drop(peer, reason)


## The account signed in on `peer_id`, or "".
func user_of(peer_id: int) -> String:
	var peer: ENetPacketPeer = _by_id.get(peer_id)
	return "" if peer == null else str(_peers[peer]["user"])


## Advances the transport and every channel once. Call from the server main loop.
func poll(delta: float) -> void:
	if _host == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	for _guard in 512:
		var event: Array = _host.service(0)
		var kind: int = event[0]
		if kind == ENetConnection.EVENT_NONE or kind == ENetConnection.EVENT_ERROR:
			break
		var peer: ENetPacketPeer = event[1]
		match kind:
			ENetConnection.EVENT_CONNECT:
				_connected(peer, now)
			ENetConnection.EVENT_DISCONNECT:
				_forget(peer)
			ENetConnection.EVENT_RECEIVE:
				_received(peer, peer.get_packet(), now)
	_housekeeping(now)
	for channel in _channels.keys():
		_call(channel, "realtime_tick", [delta])


func _connected(peer: ENetPacketPeer, now: float) -> void:
	var id := _next_id
	_next_id += 1
	_peers[peer] = {"id": id, "user": "", "token": "", "since": now, "checked": now, "count": 0, "window": now,
		"joined": {}, "address": peer.get_remote_address()}
	_by_id[id] = peer


func _received(peer: ENetPacketPeer, data: PackedByteArray, now: float) -> void:
	if not _peers.has(peer):
		return
	var state: Dictionary = _peers[peer]
	if now - float(state["window"]) >= 1.0:
		state["window"] = now
		state["count"] = 0
	state["count"] = int(state["count"]) + 1
	if int(state["count"]) > MESSAGES_PER_SECOND * 3:
		_drop(peer, "Too many messages.")
		return
	if int(state["count"]) > MESSAGES_PER_SECOND or data.size() > MAX_PACKET_BYTES:
		return
	var parser := JSON.new()
	if parser.parse(data.get_string_from_utf8()) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		return
	var message: Dictionary = parser.data
	var channel = message.get("ch", "")
	if typeof(channel) != TYPE_STRING:
		return
	if str(state["user"]).is_empty():
		_authenticate(peer, state, message)
		return
	if channel == "core" or not _channels.has(channel):
		return
	if state["joined"].has(channel):
		if message.get("op", "") == "leave":
			state["joined"].erase(channel)
			_call(channel, "realtime_leave", [state["id"], state["user"]])
			return
		_call(channel, "realtime_message", [state["id"], state["user"], message])
		return
	var verdict: Variant = _call(channel, "realtime_join", [state["id"], state["user"], message])
	if not _peers.has(peer):
		return  # the module disconnected this peer while deciding
	if verdict is bool and verdict:
		state["joined"][channel] = true
	else:
		_say(peer, {"op": "refused", "channel": channel, "reason": str(verdict) if verdict is String else "Not available."})


## Signs a peer in from its first message: {"ch":"core","op":"auth","token":...,"v":PROTOCOL}.
func _authenticate(peer: ENetPacketPeer, state: Dictionary, message: Dictionary) -> void:
	if message.get("ch", "") != "core" or message.get("op", "") != "auth":
		_drop(peer, "Sign in first.")
		return
	if not _ctx.rates.allow("realtime-auth:" + str(state["address"]), AUTH_ATTEMPTS_PER_MINUTE, 60):
		_drop(peer, "Too many sign-in attempts. Wait a minute.")
		return
	if int(message.get("v", 0)) != PROTOCOL:
		_drop(peer, "Update the game to play online.")
		return
	var token = message.get("token", "")
	var user: String = _ctx.sessions.user_for_token(token) if typeof(token) == TYPE_STRING else ""
	if user.is_empty():
		_drop(peer, "Your session has expired. Sign in again.")
		return
	state["user"] = user
	state["token"] = token
	state["checked"] = Time.get_ticks_msec() / 1000.0
	_say(peer, {"op": "ready", "channels": _channels.keys()})


## Drops peers that never signed in and peers whose session was revoked or expired.
func _housekeeping(now: float) -> void:
	for peer in _peers.keys():
		if not _peers.has(peer):
			continue
		var state: Dictionary = _peers[peer]
		if str(state["user"]).is_empty():
			if now - float(state["since"]) > AUTH_TIMEOUT_SECONDS:
				_drop(peer, "Sign in first.")
		elif now - float(state["checked"]) > RECHECK_SECONDS:
			state["checked"] = now
			if _ctx.sessions.user_for_token(str(state["token"])) != state["user"]:
				_drop(peer, "Your session has ended. Sign in again.")


func _say(peer: ENetPacketPeer, message: Dictionary) -> void:
	message["ch"] = "core"
	peer.send(CHANNEL_RELIABLE, JSON.stringify(message).to_utf8_buffer(), ENetPacketPeer.FLAG_RELIABLE)


## Tells the peer why, lets the message leave, then disconnects and forgets it.
func _drop(peer: ENetPacketPeer, reason: String) -> void:
	if not _peers.has(peer):
		return
	_say(peer, {"op": "closed", "reason": reason})
	_forget(peer)
	peer.peer_disconnect_later()


## Removes a peer's state and lets every channel it joined know it left.
func _forget(peer: ENetPacketPeer) -> void:
	if not _peers.has(peer):
		return
	var state: Dictionary = _peers[peer]
	_peers.erase(peer)
	_by_id.erase(state["id"])
	for channel in state["joined"]:
		_call(channel, "realtime_leave", [state["id"], state["user"]])


## Calls a module handler method if it exists. A handler that errors returns null.
func _call(channel: String, method: String, arguments: Array) -> Variant:
	var entry: Dictionary = _channels.get(channel, {})
	var handler: Object = entry.get("handler")
	if handler == null or not is_instance_valid(handler) or not handler.has_method(method):
		return null
	return handler.callv(method, arguments)
