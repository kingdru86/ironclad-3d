extends "res://scripts/module_page.gd"
## The Collections page: the games you have added (with favourites), games you can still add,
## and named collections of your games. The server decides which games exist and enforces the
## limits; this page only shows them.

var _games: VBoxContainer
var _catalog: VBoxContainer
var _collections: VBoxContainer
var _collection_name: LineEdit
## Library game ids ticked for the collection being created.
var _ticked: Array = []
var _library: Array = []


## Builds the static parts (titles and empty lists).
func _ready() -> void:
	add_child(heading("MY GAMES AND COLLECTIONS"))
	add_child(section("LIBRARY"))
	_games = VBoxContainer.new()
	add_child(_games)
	add_child(section("ADD A GAME"))
	_catalog = VBoxContainer.new()
	add_child(_catalog)
	add_child(section("COLLECTIONS"))
	_collections = VBoxContainer.new()
	add_child(_collections)
	_collection_name = field("New collection name")
	add_child(_collection_name)
	add_child(button("SAVE COLLECTION WITH THE TICKED GAMES", _save_collection))


## Asks the server for the library.
func refresh() -> void:
	ask("/v1/library/mine", {}, HTTPClient.METHOD_GET)


## Draws the library, or reports a failure. Every successful reply carries the full library.
func handle_reply(result: Dictionary) -> void:
	if not result.get("ok", false):
		say(str(result.get("message", result.get("error", "That did not work."))))
		return
	say("")
	_show_library(result)


## Rebuilds all three lists from one reply.
func _show_library(result: Dictionary) -> void:
	_library = result["games"] if typeof(result.get("games")) == TYPE_ARRAY else []
	var catalog: Array = result["catalog"] if typeof(result.get("catalog")) == TYPE_ARRAY else []
	clear(_games)
	clear(_catalog)
	clear(_collections)
	var owned: Array = []
	for game in _library:
		if typeof(game) != TYPE_DICTIONARY:
			continue
		owned.append(str(game.get("id", "")))
		_games.add_child(_game_row(game))
	if owned.is_empty():
		_games.add_child(label("Your library is empty.", 12, "muted"))
	_ticked = _ticked.filter(func(id): return id in owned)
	for game in catalog:
		if typeof(game) == TYPE_DICTIONARY and str(game.get("id", "")) not in owned:
			_catalog.add_child(row([label(str(game.get("name", "")), 13), button("ADD", func(): ask("/v1/library/add", {"game_id": str(game["id"])}))]))
	for collection in result.get("collections", []) if typeof(result.get("collections")) == TYPE_ARRAY else []:
		if typeof(collection) == TYPE_DICTIONARY:
			_collections.add_child(_collection_row(collection))


## One library game: a tick for the new collection, its name, a favourite star and REMOVE.
func _game_row(game: Dictionary) -> HBoxContainer:
	var id := str(game.get("id", ""))
	var tick := CheckBox.new()
	tick.button_pressed = id in _ticked
	tick.toggled.connect(func(on: bool): _toggle_tick(id, on))
	var name_text := str(game.get("name", id)) + ("" if bool(game.get("available", true)) else "  (unavailable)")
	var star := button("★" if bool(game.get("favorite", false)) else "☆", func(): ask("/v1/library/favorite", {"game_id": id, "favorite": not bool(game.get("favorite", false))}))
	return row([tick, label(name_text, 13), star, button("REMOVE", func(): ask("/v1/library/remove", {"game_id": id}))])


## One collection: its name and games, and a button to delete it (the games stay in the library).
func _collection_row(collection: Dictionary) -> HBoxContainer:
	var names: Array = []
	for id in collection.get("games", []) if typeof(collection.get("games")) == TYPE_ARRAY else []:
		for game in _library:
			if typeof(game) == TYPE_DICTIONARY and game.get("id") == id:
				names.append(str(game.get("name", id)))
	var text := "%s: %s" % [str(collection.get("name", "")), ", ".join(names) if not names.is_empty() else "no games"]
	return row([label(text, 13), button("DELETE", func(): ask("/v1/library/collection/delete", {"name": str(collection.get("name", ""))}))])


## Remembers which games are ticked.
func _toggle_tick(id: String, on: bool) -> void:
	if on and id not in _ticked:
		_ticked.append(id)
	elif not on:
		_ticked.erase(id)


## Sends the new collection (or replaces the games of one with the same name).
func _save_collection() -> void:
	ask("/v1/library/collection/save", {"name": _collection_name.text, "games": _ticked})
	_collection_name.text = ""
