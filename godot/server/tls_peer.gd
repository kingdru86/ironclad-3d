extends RefCounted

## Wraps an accepted TCP connection in TLS and presents the small StreamPeerTCP
## surface the HTTP service already uses, so plain and TLS clients share one path.
var tls := StreamPeerTLS.new()
var tcp:StreamPeerTCP

func accept(stream:StreamPeerTCP, options:TLSOptions) -> bool:
	tcp = stream
	return tls.accept_stream(stream, options) == OK

func get_status() -> int:
	tls.poll()
	match tls.get_status():
		StreamPeerTLS.STATUS_HANDSHAKING: return StreamPeerTCP.STATUS_CONNECTING
		StreamPeerTLS.STATUS_CONNECTED: return StreamPeerTCP.STATUS_CONNECTED
		_: return StreamPeerTCP.STATUS_NONE

func get_available_bytes() -> int:
	return tls.get_available_bytes() if tls.get_status() == StreamPeerTLS.STATUS_CONNECTED else 0

func get_data(bytes:int) -> Array:
	return tls.get_data(bytes)

func put_data(data:PackedByteArray) -> int:
	return tls.put_data(data)

func put_partial_data(data:PackedByteArray) -> Array:
	return tls.put_partial_data(data)

func get_connected_host() -> String:
	return tcp.get_connected_host()

func disconnect_from_host() -> void:
	tls.disconnect_from_stream()
	tcp.disconnect_from_host()
