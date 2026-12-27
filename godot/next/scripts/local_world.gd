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
	# Only this device can reach the world, which lets it use light password work (see the
	# server's password_service.gd): its one password is a random secret kept on the device.
	OS.set_environment("BIND_ADDRESS", "127.0.0.1")
	OS.set_environment("SINGLE_PLAYER_WORLD", "1")
	_server = load(SERVER_SCRIPT).new()
	add_child(_server)
	running = _server.start()
	if not running:
		_server.queue_free()
		_server = null
	return running


## True once this world has its player's account (false on the very first start).
func has_owner() -> bool:
	return _server != null and _server.ctx.store.accounts.has(ACCOUNT_NAME)


## The device's own player owns this private world, so after signing in they are made its
## Administrator (the server only promotes accounts that exist, and does nothing if already done).
func make_owner_admin() -> bool:
	OS.set_environment("BOOTSTRAP_ADMIN", ACCOUNT_NAME)
	return _server != null and _server.has_method("_bootstrap_administrators") and _server.call("_bootstrap_administrators")


func stop() -> void:
	if _server != null:
		_server.queue_free()
		_server = null
	running = false


## Where Multiplayer connects: always the game's own server (players never type an address).
## It is SERVER_FILE (the host PC on the home network); a release build replaces that file when the
## repository variable IRONCLAD_API_URL is set. Without the file it is the project setting
## `ironclad/api_url` (a local server, for development).
const SERVER_FILE := "res://config/server.json"


static func multiplayer_url(_current := "") -> String:
	var address := str(ProjectSettings.get_setting("ironclad/api_url", "http://127.0.0.1:8080"))
	if FileAccess.file_exists(SERVER_FILE):
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(SERVER_FILE))
		if saved is Dictionary and str(saved.get("api_url", "")).begins_with("http"):
			address = str(saved["api_url"])
	return address.strip_edges().rstrip("/")


const ACCOUNT_FILE := "user://local_world_account.cfg"
const ACCOUNT_NAME := "solo_player"


## The account Single Player signs in with. It only exists inside this device's own world, so
## its random password is kept next to the world's data rather than asked for.
static func account() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(ACCOUNT_FILE)
	var password := str(cfg.get_value("account", "password", ""))
	if password.length() < 24:
		password = Crypto.new().generate_random_bytes(18).hex_encode()
		cfg.set_value("account", "password", password)
		cfg.save(ACCOUNT_FILE)
	return {"username": ACCOUNT_NAME, "password": password}
