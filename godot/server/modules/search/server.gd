extends RefCounted
## Community search: one box for players, guilds, groups and events.
##
## GET /v1/search/find?q=  (2 to 40 characters, 20 searches a minute)
##   Players: an exact username or 7-digit User ID only (no browsing of names), and only when
##   the viewer may see that profile and neither has blocked the other.
##   Everything else comes from other modules: this publishes "search.query"
##   {query (lower case), viewer, friends, permissions, add} and each module that wants to be
##   found calls add.call({kind, id, title, subtitle}) for each row it lets the viewer see.
## Rows are cleaned and capped here (8 a kind, 30 in all), so a module cannot flood or inject.
## Stores nothing.

const KINDS := ["player", "guild", "group", "event"]
const PER_KIND := 8
const MOST := 30
const SEARCHES_PER_MINUTE := 20
const MIN_QUERY := 2
const MAX_QUERY := 40

var _api
var _events
var _forbidden := RegEx.new()


func module_start(context: Dictionary) -> Variant:
	_api = context["services"].get_service("core.api")
	if _api == null:
		return "core.api is not available"
	_events = context.get("events")
	_forbidden.compile("[\\x00-\\x1f\\x7f\\x{202a}-\\x{202e}\\x{2066}-\\x{2069}]")
	return true


func module_stop(_context: Dictionary) -> void:
	pass


func handle(method: String, endpoint: String, _body: Dictionary, context: Dictionary) -> Dictionary:
	if method != "GET" or endpoint.get_slice("?", 0) != "/v1/search/find":
		return _fail(404, "Not found.")
	var viewer: String = context["viewer"]
	if not context["rate"].call("search:" + viewer, SEARCHES_PER_MINUTE, 60):
		return _fail(429, "You are searching too fast.")
	var query := _query(endpoint)
	if query.length() < MIN_QUERY or query.length() > MAX_QUERY or _forbidden.search(query) != null:
		return _fail(400, "Search for 2 to %d characters." % MAX_QUERY)
	var rows: Array = []
	var found: String = _api.resolve_user(query)
	if not found.is_empty() and found != viewer and not _api.is_blocked(viewer, found) and _api.can_view_profile(found, viewer):
		rows.append({"kind": "player", "id": found, "title": found, "subtitle": "ID " + str(_api.user_id_of(found))})
	if _events != null:
		# Handlers get a copy of the event, so they hand rows back through "add".
		var gathered: Array = []
		_events.publish("search.query", {"query": query.to_lower(), "viewer": viewer, "friends": context.get("friends", []),
			"permissions": context.get("permissions", []), "add": func(row: Variant) -> void:
				if gathered.size() < MOST * 4:
					gathered.append(row)})
		rows.append_array(gathered)
	return {"code": 200, "body": {"ok": true, "query": query, "results": _clean(rows)}}


## Keeps well-formed rows of known kinds, at most PER_KIND of each and MOST in all.
func _clean(rows: Array) -> Array:
	var counts := {}
	var kept: Array = []
	for row: Variant in rows:
		if kept.size() >= MOST or not row is Dictionary or str(row.get("kind", "")) not in KINDS:
			continue
		var kind := str(row["kind"])
		if int(counts.get(kind, 0)) >= PER_KIND:
			continue
		var title := _text(row.get("title"), 60)
		if title.is_empty():
			continue
		counts[kind] = int(counts.get(kind, 0)) + 1
		kept.append({"kind": kind, "id": _text(row.get("id"), 64), "title": title, "subtitle": _text(row.get("subtitle"), 80)})
	return kept


func _text(value: Variant, most: int) -> String:
	var text := str(value) if value is String or value is int or value is float else ""
	return _forbidden.sub(text, "", true).strip_edges().left(most)


func _query(endpoint: String) -> String:
	for pair: String in endpoint.get_slice("?", 1).split("&", false) if endpoint.contains("?") else []:
		if pair.begins_with("q="):
			return pair.substr(2).uri_decode().replace("+", " ").strip_edges()
	return ""


func _fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}
