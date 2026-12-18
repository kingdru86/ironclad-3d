extends RefCounted
## The client end of the server's realtime channel: one UDP (ENet) connection,
## encrypted with DTLS when the server says it is. Knows nothing about the world:
## it signs in with the session token and passes JSON messages both ways.
##
## Use: open(), then poll() every frame. poll() returns the messages that arrived,
## each a Dictionary with "ch" set. state becomes "ready" once signed in, and
## "closed" (with close_reason) when the server refuses or the connection is lost.

const PROTOCOL := 1
const CONNECT_TIMEOUT_SECONDS := 10.0

var state := "idle"  ## idle, connecting, signing_in, ready, closed
var close_reason := ""

var _host: ENetConnection
var _peer: ENetPacketPeer
var _token := ""
var _started := 0.0


## Starts connecting to `address`:`port`. `tls_options` non-null means DTLS, checked
## against `host_name` (the name in the server's certificate).
func open(address: String, host_name: String, port: int, token: String, tls_options: TLSOptions) -> bool:
	close()
	_token = token
	_host = ENetConnection.new()
	if _host.create_host(1, 2) != OK:
		return _fail("Could not start networking.")
	if tls_options != null and _host.dtls_client_setup(host_name, tls_options) != OK:
		return _fail("Could not start encryption.")
	_peer = _host.connect_to_host(address, port, 2)
	if _peer == null:
		return _fail("Could not reach the world server.")
	state = "connecting"
	close_reason = ""
	_started = Time.get_ticks_msec() / 1000.0
	return true


## Sends one message on `channel`. Unreliable messages may be dropped (use for movement).
func send(channel: String, message: Dictionary, reliable := true) -> void:
	if _peer == null or state != "ready":
		return
	var packet := message.duplicate()
	packet["ch"] = channel
	if reliable:
		_peer.send(0, JSON.stringify(packet).to_utf8_buffer(), ENetPacketPeer.FLAG_RELIABLE)
	else:
		_peer.send(1, JSON.stringify(packet).to_utf8_buffer(), 0)


## Handles network events and returns the messages received since the last call.
func poll() -> Array:
	var received: Array = []
	if _host == null:
		return received
	if state == "connecting" and Time.get_ticks_msec() / 1000.0 - _started > CONNECT_TIMEOUT_SECONDS:
		_fail("The world server did not answer.")
		return received
	for _guard in 256:
		if _host == null:
			break
		var event: Array = _host.service(0)
		var kind: int = event[0]
		if kind == ENetConnection.EVENT_NONE:
			break
		if kind == ENetConnection.EVENT_ERROR:
			_fail("Network error.")
			break
		match kind:
			ENetConnection.EVENT_CONNECT:
				state = "signing_in"
				_peer.send(0, JSON.stringify({"ch": "core", "op": "auth", "token": _token, "v": PROTOCOL}).to_utf8_buffer(), ENetPacketPeer.FLAG_RELIABLE)
			ENetConnection.EVENT_DISCONNECT:
				_fail(close_reason if not close_reason.is_empty() else "Disconnected from the world server.")
			ENetConnection.EVENT_RECEIVE:
				var message: Variant = JSON.parse_string(_peer.get_packet().get_string_from_utf8())
				if typeof(message) != TYPE_DICTIONARY or typeof(message.get("ch", null)) != TYPE_STRING:
					continue
				if message["ch"] == "core":
					_core(message)
				else:
					received.append(message)
	return received


## Leaves politely: the server hears about it at once instead of after a timeout.
func close() -> void:
	if _peer != null:
		_peer.peer_disconnect()
	if _host != null:
		_host.flush()
		_host.destroy()
	_host = null
	_peer = null
	if state != "closed":
		state = "idle"


func _core(message: Dictionary) -> void:
	match message.get("op", ""):
		"ready":
			state = "ready"
		"closed", "denied":
			close_reason = str(message.get("reason", "The world server closed the connection."))
		"refused":
			close_reason = str(message.get("reason", "Not available."))


func _fail(reason: String) -> bool:
	close_reason = reason
	if _host != null:
		_host.destroy()
	_host = null
	_peer = null
	state = "closed"
	return false
