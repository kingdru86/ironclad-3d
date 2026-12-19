class_name LocalWorld
extends Node
## Single Player: runs the game server inside the app, for this device only.
##
## The server code is packed under res://localworld/ by tools/build_localworld.py. This node
## starts it on a fixed pair of ports with its own data folder (user://local_world), then
## points the client at it, so the normal sign-in, character and world flow works unchanged,
## offline. Builds without the packed server report `available() == false`.

const SERVER_SCRIPT := "res://localworld/auth_http.gd"
const HTTP_PORT := 18080
const REALTIME_PORT := 18081
const URL := "http://127.0.0.1:18080"

var running := false
var _server: Node


static func available() -> bool:
	return ResourceLoader.exists(SERVER_SCRIPT)


func data_dir() -> String:
	return OS.get_user_data_dir().path_join("local_world")


## Starts the server (once). Returns false when it is missing or cannot start.
func start() -> bool:
	if running:
		return true
	if not available():
		return false
	OS.set_environment("DATA_DIR", data_dir())
	OS.set_environment("HTTP_PORT", str(HTTP_PORT))
	OS.set_environment("REALTIME_PORT", str(REALTIME_PORT))
	OS.set_environment("REALTIME_ALLOW_PLAIN", "1")
	_server = load(SERVER_SCRIPT).new()
	add_child(_server)
	running = _server.start()
	if not running:
		_server.queue_free()
		_server = null
	return running


func stop() -> void:
	if _server != null:
		_server.queue_free()
		_server = null
	running = false


## Where the client should connect when the player picks Multiplayer again: the address from
## the project settings, unless a normal server address was saved. A saved local address is
## dropped so Multiplayer never points at a world that is not running.
static func multiplayer_url(current: String) -> String:
	if current == URL or current.is_empty():
		return str(ProjectSettings.get_setting("ironclad/api_url", "http://127.0.0.1:8080"))
	return current
