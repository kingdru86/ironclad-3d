extends RefCounted
## Character Showcase: a player picks one of their characters to show on their profile.
##
## Rules, all enforced here and never by the client:
##   - Only the owner changes their showcase. The character must exist on their account;
##     only its name and class are ever shown (never its gameplay data).
##   - Who sees it: "public" (anyone who may see the profile), "friends" or "private" (owner only).
##     A block in either direction hides it, and a profile the viewer may not see hides it too.
##     The answer for a hidden showcase is the same as for a player without one.
##   - The display mode must be one of the modes in this module's config (`modes`, default
##     "standard"). More modes are added by config, not by changing this file.
##   - Text with control characters or text-direction overrides is rejected, not cleaned.
## Each player's showcase is one document, so removing this module leaves core data untouched.

const VISIBILITIES := ["public", "friends", "private"]
const MAX_TAGLINE_CHARS := 80
const MAX_HIGHLIGHTS := 5
const MAX_HIGHLIGHT_CHARS := 40
const VIEWS_PER_MINUTE := 60
const SAVES_PER_MINUTE := 20

var modes: Array = ["standard"]

var _api
var _documents
var _events
## Control characters and text-direction overrides.
var _forbidden_chars := RegEx.new()


## Reads the allowed display modes from the config. Returns a message instead of true when
## core.api or document storage is unavailable or the config lists no usable mode.
func module_start(context: Dictionary) -> Variant:
	_api = context["services"].get_service("core.api")
	if _api == null:
		return "core.api is not available"
	_documents = context.get("documents")
	if _documents == null:
		return "document storage is not available"
	_events = context["events"]
	modes = []
	for mode in context["config"].get("modes", ["standard"]):
		if typeof(mode) == TYPE_STRING and not mode.strip_edges().is_empty() and mode.length() <= 24 and mode not in modes:
			modes.append(mode.strip_edges())
	if modes.is_empty():
		return "the showcase needs at least one display mode"
	_forbidden_chars.compile("[\\x00-\\x08\\x0B-\\x1F\\x7F\\x{202A}-\\x{202E}\\x{2066}-\\x{2069}]")
	return true


## Nothing is kept in memory.
func module_stop(_context: Dictionary) -> void:
	_api = null
	_documents = null


## Routes the /v1/showcase/* requests. Anything else is 404.
func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var path := endpoint.get_slice("?", 0)
	var query := endpoint.get_slice("?", 1) if endpoint.contains("?") else ""
	var viewer: String = context["viewer"]
	if method == "GET":
		match path:
			"/v1/showcase/view": return _view(viewer, query, context)
			"/v1/showcase/modes": return {"code": 200, "body": {"ok": true, "modes": modes}}
	elif method == "POST" and path == "/v1/showcase/save":
		return _save(viewer, body, context)
	return _fail(404, "Not found.")


## One player's showcase. With no `user_id` it is the viewer's own, with the list of their
## characters so they can choose. Hidden showcases answer exactly like a missing one.
func _view(viewer: String, query: String, context: Dictionary) -> Dictionary:
	if not context["rate"].call("showcase-view:" + viewer, VIEWS_PER_MINUTE, 60):
		return _fail(429, "You are refreshing too fast.")
	var lookup := _query_value(query, "user_id")
	var owner: String = viewer if lookup.is_empty() else _api.resolve_user(lookup)
	if owner.is_empty():
		return _fail(404, "No showcase.")
	var data := _load(owner)
	if owner != viewer:
		if not _may_see(viewer, owner, data, context):
			return _fail(404, "No showcase.")
	var body := {"ok": true, "owner": _api.card_of(owner), "showcase": _public(owner, data)}
	if owner == viewer:
		body["characters"] = _api.characters_of(viewer).map(_shown)
		body["modes"] = modes
	return {"code": 200, "body": body}


## Saves the viewer's showcase after checking every field.
func _save(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not context["rate"].call("showcase-save:" + viewer, SAVES_PER_MINUTE, 60):
		return _fail(429, "You are saving too fast.")
	var mode = body.get("mode", modes[0])
	if typeof(mode) != TYPE_STRING or mode not in modes:
		return _fail(400, "Choose one of the display modes.")
	var visibility = body.get("visibility", "public")
	if typeof(visibility) != TYPE_STRING or visibility not in VISIBILITIES:
		return _fail(400, "Visibility must be public, friends or private.")
	var character := _text(body.get("character"), 24)
	var known := false
	for row in _api.characters_of(viewer):
		known = known or row["name"] == character
	if character.is_empty() or not known:
		return _fail(400, "Choose one of your characters.")
	var tagline = body.get("tagline", "")
	if _bad_text(tagline) or str(tagline).strip_edges().length() > MAX_TAGLINE_CHARS:
		return _fail(400, "The tagline must be text of up to %d characters." % MAX_TAGLINE_CHARS)
	var highlights: Array = []
	var raw = body.get("highlights", [])
	if typeof(raw) != TYPE_ARRAY or raw.size() > MAX_HIGHLIGHTS:
		return _fail(400, "Give at most %d highlights." % MAX_HIGHLIGHTS)
	for entry in raw:
		if _bad_text(entry) or str(entry).strip_edges().length() > MAX_HIGHLIGHT_CHARS:
			return _fail(400, "Each highlight must be text of up to %d characters." % MAX_HIGHLIGHT_CHARS)
		if not str(entry).strip_edges().is_empty():
			highlights.append(str(entry).strip_edges())
	var data := {"v": 1, "mode": mode, "character": character, "tagline": str(tagline).strip_edges(), "highlights": highlights, "visibility": visibility}
	if not _documents.write_document(_key(viewer), data):
		return _fail(503, "Your showcase could not be saved.")
	_events.publish("showcase.updated", {"user": viewer})
	return {"code": 200, "body": {"ok": true, "showcase": _public(viewer, data)}}


# --- helpers ----------------------------------------------------------------

## True when `viewer` may see `owner`'s showcase: not blocked, allowed to see the profile, and
## inside the showcase's own visibility. A showcase that was never saved cannot be seen.
func _may_see(viewer: String, owner: String, data: Dictionary, context: Dictionary) -> bool:
	if data.is_empty() or _api.is_blocked(viewer, owner):
		return false
	if not _api.can_view_profile(owner, viewer):
		return false
	match data["visibility"]:
		"public": return true
		"friends": return viewer in context["friends"] or _api.are_friends(owner, viewer)
	return false


## The showcase as other players see it: the saved fields plus the character's name and class.
## {} when the player has none, or when the saved character no longer exists on their account.
func _public(owner: String, data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {}
	for row in _api.characters_of(owner):
		if row["name"] == data["character"]:
			return {"mode": data["mode"] if data["mode"] in modes else modes[0], "character": _shown(row), "tagline": data["tagline"], "highlights": data["highlights"], "visibility": data["visibility"]}
	return {}


## The saved showcase, or {} when there is none or it is damaged.
func _load(username: String) -> Dictionary:
	var loaded: Dictionary = _documents.read_document(_key(username), {})
	if not loaded.get("ok", false):
		return {}
	var data: Dictionary = loaded["data"]
	for key in ["mode", "character", "tagline", "visibility"]:
		if typeof(data.get(key)) != TYPE_STRING:
			return {}
	if typeof(data.get("highlights")) != TYPE_ARRAY or data["visibility"] not in VISIBILITIES:
		return {}
	return data


## The document name for a player: "s" and the digits of their User ID.
func _key(username: String) -> String:
	return "s" + _api.user_id_of(username).replace("-", "")


## Trimmed text of at most `limit` characters, or "" when the value is not clean text.
func _text(value, limit: int) -> String:
	if _bad_text(value):
		return ""
	return str(value).strip_edges().left(limit)


## True when the value is not text or holds forbidden characters. Empty text is allowed.
func _bad_text(value) -> bool:
	return typeof(value) != TYPE_STRING or _forbidden_chars.search(value.strip_edges()) != null


## The decoded value of `key` in a "a=1&b=2" query string, or "" when it is absent.
func _query_value(query: String, key: String) -> String:
	for part in query.split("&"):
		if part.begins_with(key + "="):
			return part.substr(key.length() + 1).uri_decode()
	return ""


## An error reply in the shape the router expects.
func _fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}


## What a showcase shows of a character: its name and class (never its internal id).
static func _shown(row: Dictionary) -> Dictionary:
	return {"name": str(row.get("name", "")), "class": str(row.get("class", ""))}
