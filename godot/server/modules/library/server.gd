extends RefCounted
## Game library and collections: the games a player has added, which are favourites, and
## named collections that group them.
##
## Rules, all enforced here and never by the client:
##   - Only registered games can be added. The registered games are this module's `catalog`
##     config (id and name for each); a game removed from the catalog stays in a player's
##     library but is shown as unavailable.
##   - A library is private: every request reads and changes only the signed-in player's own.
##   - A collection holds games from the player's own library; removing a game from the library
##     removes it from every collection.
##   - Limits: MAX_GAMES games and MAX_COLLECTIONS collections per player, collection names unique.
##   - Text with control characters or text-direction overrides is rejected, not cleaned.
## Each player's library is one document, so removing this module leaves core data untouched.

const MAX_GAMES := 50
const MAX_COLLECTIONS := 20
const MAX_COLLECTION_NAME_CHARS := 32
const MAX_CATALOG := 200
const READS_PER_MINUTE := 60
const CHANGES_PER_MINUTE := 30

var catalog: Array = []

var _api
var _documents
## Control characters and text-direction overrides.
var _forbidden_chars := RegEx.new()


## Reads the catalog from the config. Returns a message instead of true when core.api or
## document storage is unavailable.
func module_start(context: Dictionary) -> Variant:
	_api = context["services"].get_service("core.api")
	if _api == null:
		return "core.api is not available"
	_documents = context.get("documents")
	if _documents == null:
		return "document storage is not available"
	_forbidden_chars.compile("[\\x00-\\x08\\x0B-\\x1F\\x7F\\x{202A}-\\x{202E}\\x{2066}-\\x{2069}]")
	catalog = []
	for entry in context["config"].get("catalog", []):
		if typeof(entry) == TYPE_DICTIONARY and typeof(entry.get("id")) == TYPE_STRING and typeof(entry.get("name")) == TYPE_STRING \
				and not entry["id"].is_empty() and entry["id"].length() <= 40 and not _bad_text(entry["name"]) and catalog.size() < MAX_CATALOG \
				and not _in_catalog(entry["id"]):
			catalog.append({"id": entry["id"], "name": entry["name"].left(60)})
	return true


## Nothing is kept in memory.
func module_stop(_context: Dictionary) -> void:
	_api = null
	_documents = null


## Routes the /v1/library/* requests. Anything else is 404.
func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var path := endpoint.get_slice("?", 0)
	var viewer: String = context["viewer"]
	if method == "GET" and path == "/v1/library/mine":
		if not context["rate"].call("library-read:" + viewer, READS_PER_MINUTE, 60):
			return _fail(429, "You are refreshing too fast.")
		return _reply(viewer, _load(viewer))
	if method == "POST":
		if not context["rate"].call("library-change:" + viewer, CHANGES_PER_MINUTE, 60):
			return _fail(429, "You are changing your library too fast.")
		match path:
			"/v1/library/add": return _add(viewer, body)
			"/v1/library/remove": return _remove(viewer, body)
			"/v1/library/favorite": return _favorite(viewer, body)
			"/v1/library/collection/save": return _save_collection(viewer, body)
			"/v1/library/collection/delete": return _delete_collection(viewer, body)
	return _fail(404, "Not found.")


# --- changes ----------------------------------------------------------------

## Adds a registered game to the viewer's library. Adding a game twice does nothing.
func _add(viewer: String, body: Dictionary) -> Dictionary:
	var id := _id_of(body)
	if id.is_empty() or not _in_catalog(id):
		return _fail(404, "That game is not available.")
	var data := _load(viewer)
	if _index_of(data["games"], id) >= 0:
		return _reply(viewer, data)
	if data["games"].size() >= MAX_GAMES:
		return _fail(409, "Your library is full.")
	data["games"].append({"id": id, "added_at": Time.get_unix_time_from_system(), "favorite": false})
	return _store(viewer, data)


## Removes a game from the library and from every collection.
func _remove(viewer: String, body: Dictionary) -> Dictionary:
	var id := _id_of(body)
	var data := _load(viewer)
	var index := _index_of(data["games"], id)
	if index < 0:
		return _fail(404, "That game is not in your library.")
	data["games"].remove_at(index)
	for collection in data["collections"]:
		collection["games"].erase(id)
	return _store(viewer, data)


## Marks or unmarks a favourite. `favorite` must be true or false.
func _favorite(viewer: String, body: Dictionary) -> Dictionary:
	var id := _id_of(body)
	var data := _load(viewer)
	var index := _index_of(data["games"], id)
	if index < 0 or typeof(body.get("favorite")) != TYPE_BOOL:
		return _fail(400, "Give a game in your library and favorite true or false.")
	data["games"][index]["favorite"] = body["favorite"]
	return _store(viewer, data)


## Creates a collection, or replaces the games of the one with the same name (ignoring case).
func _save_collection(viewer: String, body: Dictionary) -> Dictionary:
	var name = body.get("name")
	if _bad_text(name) or str(name).strip_edges().is_empty() or str(name).strip_edges().length() > MAX_COLLECTION_NAME_CHARS:
		return _fail(400, "A collection name needs 1 to %d characters." % MAX_COLLECTION_NAME_CHARS)
	var wanted = body.get("games", [])
	if typeof(wanted) != TYPE_ARRAY or wanted.size() > MAX_GAMES:
		return _fail(400, "Give a list of games.")
	var data := _load(viewer)
	var games: Array = []
	for id in wanted:
		if typeof(id) != TYPE_STRING or _index_of(data["games"], id) < 0:
			return _fail(400, "Collections can only hold games from your library.")
		if id not in games:
			games.append(id)
	var clean_name := str(name).strip_edges()
	var found := false
	for collection in data["collections"]:
		if collection["name"].to_lower() == clean_name.to_lower():
			collection["games"] = games
			found = true
	if not found:
		if data["collections"].size() >= MAX_COLLECTIONS:
			return _fail(409, "You have %d collections already." % MAX_COLLECTIONS)
		data["collections"].append({"name": clean_name, "games": games})
	return _store(viewer, data)


## Deletes a collection by name (ignoring case). The games stay in the library.
func _delete_collection(viewer: String, body: Dictionary) -> Dictionary:
	var name = body.get("name")
	if typeof(name) != TYPE_STRING:
		return _fail(400, "Give the collection's name.")
	var data := _load(viewer)
	var kept: Array = data["collections"].filter(func(collection: Dictionary) -> bool: return collection["name"].to_lower() != name.strip_edges().to_lower())
	if kept.size() == data["collections"].size():
		return _fail(404, "Collection not found.")
	data["collections"] = kept
	return _store(viewer, data)


# --- helpers ----------------------------------------------------------------

## Saves the player's library and answers with the new state.
func _store(viewer: String, data: Dictionary) -> Dictionary:
	if not _documents.write_document(_key(viewer), data):
		return _fail(503, "That change could not be saved.")
	return _reply(viewer, data)


## The library as the player sees it: each game with its name (or unavailable), the favourites,
## the collections, and the catalog of games they could still add.
func _reply(_viewer: String, data: Dictionary) -> Dictionary:
	var games: Array = []
	for game in data["games"]:
		var index := _catalog_index(game["id"])
		games.append({"id": game["id"], "name": catalog[index]["name"] if index >= 0 else game["id"],
			"available": index >= 0, "favorite": game["favorite"], "added_at": game["added_at"]})
	return {"code": 200, "body": {"ok": true, "games": games, "collections": data["collections"], "catalog": catalog}}


## The player's saved library with every field the right type.
func _load(username: String) -> Dictionary:
	var loaded: Dictionary = _documents.read_document(_key(username), {})
	var data := {"v": 1, "games": [], "collections": []}
	if not loaded.get("ok", false):
		return data
	var saved: Dictionary = loaded["data"]
	for game in saved.get("games", []) if typeof(saved.get("games")) == TYPE_ARRAY else []:
		if typeof(game) == TYPE_DICTIONARY and typeof(game.get("id")) == TYPE_STRING and _index_of(data["games"], game["id"]) < 0:
			data["games"].append({"id": game["id"], "added_at": float(game.get("added_at", 0)), "favorite": typeof(game.get("favorite")) == TYPE_BOOL and game["favorite"]})
	for collection in saved.get("collections", []) if typeof(saved.get("collections")) == TYPE_ARRAY else []:
		if typeof(collection) == TYPE_DICTIONARY and typeof(collection.get("name")) == TYPE_STRING and typeof(collection.get("games")) == TYPE_ARRAY:
			var ids: Array = []
			for id in collection["games"]:
				if typeof(id) == TYPE_STRING and _index_of(data["games"], id) >= 0 and id not in ids:
					ids.append(id)
			data["collections"].append({"name": collection["name"], "games": ids})
	return data


## The document name for a player: "l" and the digits of their User ID.
func _key(username: String) -> String:
	return "l" + _api.user_id_of(username).replace("-", "")


## The game id in a request, or "" when it is not clean text.
func _id_of(body: Dictionary) -> String:
	var id = body.get("game_id")
	return str(id).strip_edges() if typeof(id) == TYPE_STRING and not _bad_text(id) and id.strip_edges().length() <= 40 else ""


## Position of a game id in a list of games, or -1.
func _index_of(games: Array, id: String) -> int:
	for index in games.size():
		if games[index]["id"] == id:
			return index
	return -1


## Position of a game id in the catalog, or -1.
func _catalog_index(id: String) -> int:
	return _index_of(catalog, id)


## True when the game id is in the catalog.
func _in_catalog(id: String) -> bool:
	return _catalog_index(id) >= 0


## True when the value is not text or holds forbidden characters. Empty text is allowed.
func _bad_text(value) -> bool:
	return typeof(value) != TYPE_STRING or _forbidden_chars.search(value.strip_edges()) != null


## An error reply in the shape the router expects.
func _fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}
