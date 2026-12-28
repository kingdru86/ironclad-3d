extends Node2D
## The 2.5D arena's network link shared by client and server: ENet peer, protocol version and RPCs.

const World = preload("res://shared/world.gd")
const VERSION = 5
var peer := ENetMultiplayerPeer.new()
var port := int(OS.get_environment("PORT")) if OS.has_environment("PORT") else 7400

@rpc("any_peer", "call_remote", "reliable")
func request(version: int, command: String, data: String):
	if multiplayer.is_server():
		receive(multiplayer.get_remote_sender_id(), version, command, data)

@rpc("authority", "call_remote", "reliable")
func notice(message: String):
	status(message)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func snapshot(frame: Dictionary):
	display(frame)

func receive(_id, _version, _command, _data): pass
func status(_message): pass
func display(_frame): pass
