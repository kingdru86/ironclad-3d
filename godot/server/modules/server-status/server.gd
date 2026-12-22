extends RefCounted
## Server status for the community: how many are playing (in all and per game version, from
## world-network when it runs), how long the server has been up, and the maintenance notice that
## staff with "server.manage" set. The notice is one saved document ("maintenance"); everything
## else is read live, so removing the module loses only the notice.

const READS_PER_MINUTE := 30
const MAX_MESSAGE_CHARS := 200
## Notices for maintenance more than this far ahead are refused (30 days).
const MAX_AHEAD_SECONDS := 2592000

var _services
var _documents
var _started_at := 0.0
var _maintenance: Dictionary = {}
var _forbidden := RegEx.new()


func module_start(context: Dictionary) -> Variant:
	_services = context["services"]
	_documents = context.get("documents")
	if _documents == null:
		return "document storage is required"
	_forbidden.compile("[\\x00-\\x08\\x0b\\x0c\\x0e-\\x1f\\x7f\\x{202a}-\\x{202e}\\x{2066}-\\x{2069}]")
	var read: Variant = _documents.read_document("maintenance", {})
	if not read is Dictionary or read.get("ok") != true:
		return "the maintenance notice could not be read"
	_maintenance = read["data"] if read.get("data") is Dictionary and read["data"].get("message") is String else {}
	_started_at = Time.get_unix_time_from_system()
	return true


func module_stop(_context: Dictionary) -> void:
	_maintenance = {}


## GET /v1/status/summary; POST /v1/status/maintenance {message, starts_at} or {clear: true}.
func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var path := endpoint.get_slice("?", 0)
	var viewer: String = context["viewer"]
	if method == "GET" and path == "/v1/status/summary":
		if not context["rate"].call("status:" + viewer, READS_PER_MINUTE, 60):
			return _fail(429, "You are refreshing too fast.")
		return {"code": 200, "body": _summary()}
	if method == "POST" and path == "/v1/status/maintenance":
		if not "server.manage" in context.get("permissions", []):
			return _fail(403, "Only server staff can post maintenance notices.")
		return _set_maintenance(body)
	return _fail(404, "Not found.")


func _summary() -> Dictionary:
	var shown := {"ok": true, "status": "online", "uptime_seconds": int(Time.get_unix_time_from_system() - _started_at), "maintenance": null}
	var world: Object = _services.get_service("world.players") if _services != null else null
	if world != null and world.has_method("population"):
		var population: Variant = world.call("population")
		if population is Dictionary:
			shown["population"] = population
	if not _maintenance.is_empty():
		shown["maintenance"] = _maintenance.duplicate()
		if float(_maintenance.get("starts_at", 0)) <= Time.get_unix_time_from_system():
			shown["status"] = "maintenance"
	return shown


func _set_maintenance(body: Dictionary) -> Dictionary:
	var next := {}
	if body.get("clear") != true:
		var message: Variant = body.get("message")
		var starts: Variant = body.get("starts_at", Time.get_unix_time_from_system())
		var now := Time.get_unix_time_from_system()
		if not message is String or message.strip_edges().is_empty() or message.length() > MAX_MESSAGE_CHARS or _forbidden.search(message) != null:
			return _fail(400, "Write a notice of 1 to %d characters." % MAX_MESSAGE_CHARS)
		if not (starts is float or starts is int) or float(starts) < now - 60 or float(starts) > now + MAX_AHEAD_SECONDS:
			return _fail(400, "Choose a start time from now to 30 days ahead.")
		next = {"message": message.strip_edges(), "starts_at": floorf(float(starts))}
	if not _documents.write_document("maintenance", next):
		return _fail(503, "The notice could not be saved.")
	_maintenance = next
	return {"code": 200, "body": _summary()}


func _fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}
