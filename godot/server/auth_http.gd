extends Node

## The account server's composition root. It builds the services, wires them to one
## shared context and starts the HTTP transport. It holds no business logic.
##
## Layout (all under res://core/):
##   http_server      sockets, TLS, parsing, limits, worker jobs, responses
##   http_router      endpoint -> service mapping (modules are reached by URL prefix)
##   auth_service     registration, login, recovery codes, passwords, sessions list
##   session_service  session tokens
##   password_service hashing and password policy
##   profile_service  profiles and the one visibility rule
##   friends_service  the friend relationship
##   character_service the account's characters
##   admin_service    staff tools, audit trail, module switch
##   account_store    JSON or database persistence for accounts
##   rate_limiter     abuse counters
##   realtime_service the UDP channel modules use for fast messages (REALTIME_PORT)
## Optional features are modules (see module_service.gd), never code in this list.

const ServerContextType := preload("res://core/server_context.gd")
const AccountStoreType := preload("res://core/account_store.gd")
const PasswordServiceType := preload("res://core/password_service.gd")
const SessionServiceType := preload("res://core/session_service.gd")
const ProfileServiceType := preload("res://core/profile_service.gd")
const FriendsServiceType := preload("res://core/friends_service.gd")
const CharacterServiceType := preload("res://core/character_service.gd")
const AuthServiceType := preload("res://core/auth_service.gd")
const AdminServiceType := preload("res://core/admin_service.gd")
const HttpRouterType := preload("res://core/http_router.gd")
const HttpServerType := preload("res://core/http_server.gd")
const ModuleApiType := preload("res://core/module_api.gd")
const RealtimeServiceType := preload("res://core/realtime_service.gd")
const Fields := preload("res://core/request_fields.gd")

const DEFAULT_HTTP_PORT := 8080
const MAX_SESSIONS := SessionServiceType.MAX_SESSIONS
const DUMMY_HASH := PasswordServiceType.DUMMY_HASH

var ctx := ServerContextType.new()
var http


func _init() -> void:
	ctx.register_limit_per_hour = Fields.env_int("REGISTER_LIMIT_PER_HOUR", 10)
	ctx.store = AccountStoreType.new(ctx)
	ctx.passwords = PasswordServiceType.new(ctx)
	ctx.sessions = SessionServiceType.new(ctx)
	ctx.profiles = ProfileServiceType.new(ctx)
	ctx.friends = FriendsServiceType.new(ctx)
	ctx.characters = CharacterServiceType.new(ctx)
	ctx.auth = AuthServiceType.new(ctx)
	ctx.admin = AdminServiceType.new(ctx)
	ctx.router = HttpRouterType.new(ctx)
	ctx.realtime = RealtimeServiceType.new(ctx)
	http = HttpServerType.new(ctx)


func start() -> bool:
	randomize()
	ctx.store.path = OS.get_environment("DATA_DIR") if OS.has_environment("DATA_DIR") else "user://"
	DirAccess.make_dir_recursive_absolute(ctx.store.path)
	ctx.audit.configure(ctx.store.path)
	if not ctx.admin.load_permission_policy():
		return false
	if not ctx.store.load_all():
		return false
	if not ctx.admin.bootstrap_administrators():
		return false
	ctx.modules.core_services = {"core.api": ModuleApiType.new(ctx), "core.realtime": ctx.realtime}
	ctx.modules.start(ctx.store.path, ctx.store.repository)
	if not _start_update_distribution():
		return false
	if not http.load_tls():
		return false
	# REALTIME_PORT (blank or 0 = off) opens the UDP channel, encrypted with the TLS
	# certificate when there is one; see realtime_service.gd.
	if not ctx.realtime.start(Fields.env_int("REALTIME_PORT", 0), http.tls_options,
			OS.get_environment("REALTIME_ALLOW_PLAIN") == "1", Fields.env_int("REALTIME_MAX_PEERS", 256), bind_address()):
		return false
	# HTTPS_PORT (blank or 0 = off) adds HTTPS next to plain HTTP; see http_server.listen.
	return http.listen(Fields.env_int("HTTP_PORT", DEFAULT_HTTP_PORT), Fields.env_int("HTTPS_PORT", 0), bind_address())


## Where the ports listen: every network ("*") unless BIND_ADDRESS names one, such as the
## Single Player world's 127.0.0.1, which only its own device can reach.
static func bind_address() -> String:
	var wanted := OS.get_environment("BIND_ADDRESS").strip_edges()
	return wanted if not wanted.is_empty() else "*"


func _process(delta) -> void:
	http.poll()
	ctx.realtime.poll(delta)


func _exit_tree() -> void:
	ctx.realtime.stop()


func _start_update_distribution() -> bool:
	var update_dir := OS.get_environment("UPDATE_DIR")
	if update_dir.is_empty():
		return true
	var distribution_script = load("res://update_distribution.gd")
	if distribution_script == null:
		return false
	http.update_distribution = distribution_script.new()
	http.update_distribution.directory = update_dir
	return true


## Shortcuts for the entry point and for tests; each simply reads a service's state.
var port: int:
	get:
		return http.port

## The separate HTTPS port, or 0 when HTTPS_PORT is off.
var https_port: int:
	get:
		return http.https_port

var path: String:
	get:
		return ctx.store.path
	set(value):
		ctx.store.path = value

var accounts: Dictionary:
	get:
		return ctx.store.accounts
	set(value):
		ctx.store.accounts = value

var repository:
	get:
		return ctx.store.repository

var permissions:
	get:
		return ctx.permissions

var audit:
	get:
		return ctx.audit

var modules:
	get:
		return ctx.modules

var rates: Dictionary:
	get:
		return ctx.rates.buckets

var request_ip: String:
	get:
		return ctx.request_ip
	set(value):
		ctx.request_ip = value

var use_worker: bool:
	get:
		return http.use_worker
	set(value):
		http.use_worker = value

var precomputed: Dictionary:
	get:
		return ctx.passwords.precomputed
	set(value):
		ctx.passwords.precomputed = value

var credentials:
	get:
		return ctx.passwords.credentials

var register_limit_per_hour: int:
	get:
		return ctx.register_limit_per_hour
	set(value):
		ctx.register_limit_per_hour = value


## Compatibility seam: regression tests drive these directly. New code should use
## the services on `ctx`.
func _route(method: String, endpoint: String, headers: PackedStringArray, body: Dictionary) -> Dictionary:
	return ctx.router.route(method, endpoint, headers, body)


func _handle_register(body: Dictionary) -> Dictionary:
	return ctx.auth.handle_register(body)


func _heavy_plan(method: String, endpoint: String, headers: PackedStringArray, body: Dictionary) -> Array:
	return ctx.auth.heavy_plan(method, endpoint, headers, body)


func _load() -> bool:
	return ctx.store.load_all()


func _normalize_accounts() -> bool:
	return ctx.store.normalize()


func _bootstrap_administrators() -> bool:
	return ctx.admin.bootstrap_administrators()


func _login(name: String, device := "") -> Dictionary:
	return ctx.auth.login(name, device)


func _user_for_token(token: String) -> String:
	return ctx.sessions.user_for_token(token)


func _new_session(account_name: String, device: String) -> String:
	return ctx.sessions.create(account_name, device)


func _new_user_id() -> String:
	return ctx.store.new_user_id()


func _has_active_session(row: Dictionary) -> bool:
	return ctx.sessions.has_active(row)


func _verify_password(password: String, encoded: String) -> bool:
	return ctx.passwords.verify_password(password, encoded)


func _verify_key(password: String, encoded: String) -> String:
	return ctx.passwords.verify_key(password, encoded)


func _rate(bucket: String, limit: int, window: int, consume := true) -> bool:
	return ctx.rates.allow(bucket, limit, window, consume)
