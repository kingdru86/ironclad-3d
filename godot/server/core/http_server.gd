extends "res://core/service_base.gd"
## The HTTP/1.1 transport: sockets, optional TLS, request parsing, size and time limits,
## worker-thread jobs for slow password hashing, and response writing.
## It knows nothing about accounts; parsed requests go to the router.

const TlsPeerType := preload("res://tls_peer.gd")
const MAX_DEFERRED_CLIENTS := 8
const MAX_CLIENTS := 64
const REQUEST_TIMEOUT_MS := 10000
const DEFERRED_TIMEOUT_MS := 60000
const STATUS_TEXT := {
	200: "OK",
	204: "No Content",
	400: "Bad Request",
	401: "Unauthorized",
	403: "Forbidden",
	404: "Not Found",
	409: "Conflict",
	413: "Payload Too Large",
	429: "Too Many Requests",
	503: "Service Unavailable",
}

## Listens on `port`. It speaks HTTPS when TLS is loaded and no separate HTTPS port is set,
## otherwise plain HTTP.
var listener := TCPServer.new()
## Listens on `https_port` when both protocols are served at once; otherwise unused.
var tls_listener := TCPServer.new()
var clients: Array[Dictionary] = []
## Set by `load_tls` from TLS_CERT and TLS_KEY (PEM files). Null means no HTTPS at all.
var tls_options: TLSOptions
var trust_proxy := OS.get_environment("TRUST_PROXY") == "1"
var use_worker := true
## Replies smaller than this many bytes are never compressed.
const GZIP_MIN_BYTES := 1024
## Sockets whose request said it accepts gzip, so `_reply` can compress for them.
var _accepts_gzip := {}
var update_distribution
var port := 8080
## 0 means "no separate HTTPS port". See `listen`.
var https_port := 0


## Opens the listening sockets. Three setups are possible:
##   - no TLS, `wanted_https_port` 0: plain HTTP on `wanted_port`.
##   - TLS, `wanted_https_port` 0: HTTPS only, on `wanted_port` (plain HTTP is refused there).
##   - TLS and a `wanted_https_port`: plain HTTP on `wanted_port` and HTTPS on
##     `wanted_https_port`, both answered by the same router, at the same time.
## Fails (returns false) when an HTTPS port is asked for without TLS, when both ports are the
## same, or when a port cannot be opened. It never quietly drops the HTTPS side.
func listen(wanted_port: int, wanted_https_port: int = 0, bind_address := "*") -> bool:
	port = wanted_port
	https_port = wanted_https_port
	if https_port != 0:
		if tls_options == null:
			push_error("HTTPS_PORT needs TLS_CERT and TLS_KEY.")
			return false
		if https_port == port:
			push_error("HTTPS_PORT must differ from HTTP_PORT.")
			return false
	if listener.listen(port, bind_address) != OK:
		return false
	if https_port != 0 and tls_listener.listen(https_port, bind_address) != OK:
		listener.stop()
		return false
	return true


## True when the server answers plain HTTP somewhere (on `port`).
func serves_plain_http() -> bool:
	return tls_options == null or https_port != 0


## Advances every connection once. Call from the main loop.
func poll() -> void:
	_accept_connections(listener, null if serves_plain_http() else tls_options)
	if https_port != 0:
		_accept_connections(tls_listener, tls_options)
	for client in clients.duplicate():
		if _service_client(client):
			clients.erase(client)


## Takes every waiting connection from `server`. With `options` each one is wrapped in TLS
## first; without, it is used as plain HTTP. Beyond MAX_CLIENTS (both ports together)
## new connections are closed at once.
func _accept_connections(server: TCPServer, options: TLSOptions) -> void:
	while server.is_connection_available():
		var incoming := server.take_connection()
		if clients.size() >= MAX_CLIENTS:
			incoming.disconnect_from_host()
			continue
		var peer: Variant = incoming
		if options != null:
			var secured := TlsPeerType.new()
			if not secured.accept(incoming, options):
				incoming.disconnect_from_host()
				continue
			peer = secured
		clients.append({
			"socket": peer,
			"buffer": PackedByteArray(),
			"started": Time.get_ticks_msec(),
			"ip": incoming.get_connected_host(),
		})


func _age_ms(client: Dictionary) -> int:
	return Time.get_ticks_msec() - int(client.started)


## Advances one connection. Returns true when it is finished and can be dropped.
func _service_client(client: Dictionary) -> bool:
	var socket = client.socket
	if socket.get_status() == StreamPeerTCP.STATUS_NONE:
		return true
	if client.has("deferred"):
		if _finish_deferred(client):
			return true
		if _age_ms(client) > DEFERRED_TIMEOUT_MS:
			socket.disconnect_from_host()
			return true
		return false
	if client.has("download"):
		if update_distribution.send(client):
			return true
		if _age_ms(client) > REQUEST_TIMEOUT_MS:
			client.download.close()
			socket.disconnect_from_host()
			return true
		return false
	if socket.get_available_bytes() > 0:
		client.buffer.append_array(socket.get_data(mini(socket.get_available_bytes(), 65537))[1])
	if client.buffer.size() > _request_limit(client):
		_reply(socket, 413, {"ok": false, "error": "Request too large."})
		return true
	if _handle(client):
		return true
	if _age_ms(client) > REQUEST_TIMEOUT_MS:
		socket.disconnect_from_host()
		return true
	return false


## Largest request (headers plus body) accepted for the endpoint being requested.
func _request_limit(client: Dictionary) -> int:
	var first_line: PackedStringArray = client.buffer.get_string_from_utf8().get_slice("\r\n", 0).split(" ")
	return ctx.modules.body_limit_for(str(first_line[1]) if first_line.size() > 1 else "") + 4096


## Declared body length, or {"error": message} for unsupported or invalid headers.
func _read_content_length(lines: PackedStringArray, endpoint: String) -> Dictionary:
	var length := 0
	var seen := false
	for line in lines:
		var lowered := line.to_lower()
		if lowered.begins_with("transfer-encoding:"):
			return {"error": "Unsupported transfer encoding."}
		if lowered.begins_with("content-length:"):
			var value := line.substr(line.find(":") + 1).strip_edges()
			if seen or not value.is_valid_int() or int(value) < 0 or int(value) > ctx.modules.body_limit_for(endpoint):
				return {"error": "Invalid content length."}
			seen = true
			length = int(value)
	return {"length": length}


## Parses one request once its body has fully arrived. Returns true when a reply was
## sent; false when more data is needed or the work was handed to worker threads.
func _handle(client: Dictionary) -> bool:
	var raw: String = client.buffer.get_string_from_utf8()
	var split := raw.find("\r\n\r\n")
	if split < 0:
		return false
	var lines := raw.substr(0, split).split("\r\n")
	var request := lines[0].split(" ")
	if request.size() < 2:
		return _reply(client.socket, 400, {"ok": false, "error": "bad request"})
	var method := request[0]
	var endpoint := request[1]
	if Fields.header(lines, "accept-encoding").to_lower().contains("gzip"):
		# Entries are removed when the reply is sent; the cap stops dropped connections from piling up.
		if _accepts_gzip.size() > 256:
			_accepts_gzip.clear()
		_accepts_gzip[client.socket] = true
	if method == "GET" and update_distribution != null and update_distribution.begin(endpoint.get_slice("?", 0), client):
		return false
	var declared := _read_content_length(lines, endpoint)
	if declared.has("error"):
		return _reply(client.socket, 400, {"ok": false, "error": declared.error})
	var body := raw.substr(split + 4)
	if body.to_utf8_buffer().size() < int(declared.length):
		return false
	var json := {}
	if not body.is_empty():
		var parsed = JSON.parse_string(body)
		if not parsed is Dictionary:
			return _reply(client.socket, 400, {"ok": false, "error": "JSON object required."})
		json = parsed
	ctx.request_ip = _client_ip(client, lines)
	if use_worker and ctx.store.refresh():
		var plan: Array = ctx.auth.heavy_plan(method, endpoint, lines, json)
		if not plan.is_empty():
			return _defer(client, method, endpoint, lines, json, plan)
	var result: Dictionary = ctx.router.route(method, endpoint, lines, json)
	return _reply(client.socket, int(result.code), result.body)


## Starts the password work on worker threads and parks the request until it is done.
## Returns true only if the server was too busy and replied with 503 instead.
func _defer(client: Dictionary, method: String, endpoint: String, lines: PackedStringArray, json: Dictionary, plan: Array) -> bool:
	var waiting := 0
	for other in clients:
		if other.has("deferred"):
			waiting += 1
	if waiting >= MAX_DEFERRED_CLIENTS:
		return _reply(client.socket, 503, {"ok": false, "error": "Server is busy. Try again shortly."})
	var results: Array = []
	results.resize(plan.size())
	var ids: Array = []
	for index in plan.size():
		ids.append(WorkerThreadPool.add_task(ctx.passwords.run_job.bind(plan[index], results, index)))
	client.deferred = {
		"method": method, "endpoint": endpoint, "lines": lines, "json": json,
		"ids": ids, "jobs": plan, "results": results, "ip": ctx.request_ip,
	}
	client.started = Time.get_ticks_msec()
	return false


func _finish_deferred(client: Dictionary) -> bool:
	var work: Dictionary = client.deferred
	for id in work.ids:
		if not WorkerThreadPool.is_task_completed(id):
			return false
	for id in work.ids:
		WorkerThreadPool.wait_for_task_completion(id)
	ctx.passwords.precomputed = {}
	for index in work.jobs.size():
		ctx.passwords.precomputed[work.jobs[index].key] = work.results[index]
	ctx.request_ip = str(work.ip)
	var result: Dictionary = ctx.router.route(work.method, work.endpoint, work.lines, work.json)
	ctx.passwords.precomputed = {}
	return _reply(client.socket, int(result.code), result.body)


func _client_ip(client: Dictionary, headers: PackedStringArray) -> String:
	var address := str(client.get("ip", "unknown"))
	if trust_proxy:
		var forwarded := Fields.header(headers, "x-forwarded-for")
		if forwarded != "":
			address = forwarded.split(",")[-1].strip_edges()
	return address.substr(0, 64)


## Sends a JSON reply and closes the connection. Replies of GZIP_MIN_BYTES or more are
## gzip-compressed when the request said it accepts gzip, which saves a lot on slow mobile
## networks (feeds and conversations are repetitive text).
func _reply(socket, code: int, body: Dictionary) -> bool:
	var payload := PackedByteArray() if code == 204 else JSON.stringify(body).to_utf8_buffer()
	var compressed := false
	if _accepts_gzip.erase(socket) and payload.size() >= GZIP_MIN_BYTES:
		payload = payload.compress(FileAccess.COMPRESSION_GZIP)
		compressed = true
	var head := "HTTP/1.1 %d %s\r\n" % [code, STATUS_TEXT.get(code, "Status")]
	head += "Content-Type: application/json\r\n"
	head += "Content-Length: %d\r\n" % payload.size()
	if compressed:
		head += "Content-Encoding: gzip\r\n"
	head += "Vary: Accept-Encoding\r\n"
	# Responses carry session tokens, so they must never be cached.
	head += "Cache-Control: no-store\r\n"
	head += "X-Content-Type-Options: nosniff\r\n"
	head += "Access-Control-Allow-Origin: *\r\n"
	head += "Access-Control-Allow-Headers: Content-Type, Authorization\r\n"
	head += "Connection: close\r\n\r\n"
	socket.put_data(head.to_utf8_buffer() + payload)
	socket.disconnect_from_host()
	return true


## Optional TLS from TLS_CERT and TLS_KEY. Both blank means no TLS (returns true). One of
## them blank, a missing file or an unreadable PEM returns false, so the server stops
## instead of silently serving plain HTTP. Whether plain HTTP is also served is decided by
## `listen` (HTTPS_PORT).
func load_tls() -> bool:
	var cert_path := OS.get_environment("TLS_CERT")
	var key_path := OS.get_environment("TLS_KEY")
	if cert_path.is_empty() and key_path.is_empty():
		return true
	if cert_path.is_empty() or key_path.is_empty() or not FileAccess.file_exists(cert_path) or not FileAccess.file_exists(key_path):
		push_error("TLS_CERT and TLS_KEY must both name existing PEM files.")
		return false
	var certificate := X509Certificate.new()
	var key := CryptoKey.new()
	if certificate.load(cert_path) != OK or key.load(key_path) != OK:
		push_error("Could not read the TLS certificate or private key.")
		return false
	tls_options = TLSOptions.server(key, certificate)
	return true
