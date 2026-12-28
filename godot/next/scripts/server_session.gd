class_name ServerSession
extends RefCounted
## A minimal connection to a world server: connect, disconnect and send actions.

signal connected
signal disconnected
signal state_received(state: Dictionary)

var world_id := "eternal"
var connected_to_server := false

func connect_to_world(address: String, port: int) -> void:
	# Transport implementation is intentionally isolated from screen flow.
	connected_to_server=true
	connected.emit()

func disconnect_from_world() -> void:
	connected_to_server=false
	disconnected.emit()

func send_action(action: String, payload: Dictionary={}) -> void:
	if not connected_to_server:
		return
	# The authoritative server adapter will own validation and replication.
