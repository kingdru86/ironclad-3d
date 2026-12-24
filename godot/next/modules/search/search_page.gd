extends "res://scripts/module_page.gd"
## The SEARCH page: a box and the results grouped by kind. A player opens their profile; a group
## or event opens its page; a guild shows its members and world.

const HEADINGS := {"player": "PLAYERS", "guild": "GUILDS", "group": "GROUPS", "event": "EVENTS"}

var context: Dictionary
var _box: LineEdit
var _results: VBoxContainer


func _ready() -> void:
	add_child(heading("SEARCH"))
	_box = field("Player name or ID, guild, group or event")
	_box.name = "SearchField"
	_box.max_length = 40
	_box.text_submitted.connect(func(_text): find())
	var go := button("SEARCH", find)
	go.name = "SearchGo"
	add_child(row([_box, go]))
	_results = VBoxContainer.new()
	_results.name = "SearchResults"
	_results.add_theme_constant_override("separation", 4)
	add_child(_results)


func find() -> void:
	var query := _box.text.strip_edges()
	if query.length() < 2:
		say("Type at least 2 characters.")
		return
	say("Searching…")
	ask("/v1/search/find?q=" + query.uri_encode(), {}, HTTPClient.METHOD_GET)


func handle_reply(result: Dictionary) -> void:
	if not result.get("ok", false):
		say(str(result.get("error", result.get("message", "Search is not available right now."))))
		return
	clear(_results)
	var rows: Array = result.get("results", []) if result.get("results") is Array else []
	say("Nothing found." if rows.is_empty() else "")
	for kind: String in HEADINGS:
		var mine := rows.filter(func(r): return r is Dictionary and r.get("kind") == kind)
		if mine.is_empty():
			continue
		_results.add_child(section(HEADINGS[kind]))
		for found: Dictionary in mine:
			_results.add_child(_row(found))


func _row(found: Dictionary) -> Button:
	var line := button("%s   %s" % [str(found.get("title", "")), str(found.get("subtitle", ""))], func(): _open(found))
	line.name = "Result_" + str(found.get("kind", ""))
	line.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return line


func _open(found: Dictionary) -> void:
	var navigation: Dictionary = context.get("navigation", {}) if context.get("navigation") is Dictionary else {}
	match str(found.get("kind", "")):
		"player":
			if context.get("open_profile") is Callable:
				context.open_profile.call(str(found.get("id", "")))
		"group":
			if navigation.get("GROUPS") is Callable:
				navigation["GROUPS"].call()
		"event":
			if navigation.get("EVENTS") is Callable:
				navigation["EVENTS"].call()
		_:
			say("%s: %s" % [str(found.get("title", "")), str(found.get("subtitle", ""))])
