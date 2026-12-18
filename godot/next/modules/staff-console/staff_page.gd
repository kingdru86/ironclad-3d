extends "res://scripts/module_page.gd"
## The staff console page: a heading, one button per tab, and the body the chosen tab fills.
## The tabs come from the parts (see provider.gd). This page only displays what the server
## returns and sends the requested change; the server decides who is allowed to do what and
## records every change in the audit log.
##
## The permission gate: when the signed-in account's permissions are known, a tab is shown only
## to accounts holding one of the permissions it names. When they are not known, every tab shows
## and the server's refusal is shown instead.

const NO_TABS_TEXT := "No staff tools are switched on."
const NO_ACCESS_TEXT := "Your account has no staff tools."

## The tabs shown, as [{id, title, part}], in order.
var tabs: Array = []
## The tab being shown, or "".
var current := ""
## Where the chosen tab draws.
var body: VBoxContainer
var _tab_row: HBoxContainer
var _empty_text := ""


## Keeps the parts' tabs the account may use. Called once, after `start`.
func setup(parts: Array, account) -> void:
	var held = account.get("permissions") if typeof(account) == TYPE_DICTIONARY else null
	for part in parts:
		var tab: Dictionary = part.staff_tab()
		if typeof(held) == TYPE_ARRAY and not allowed(tab.get("permissions", []), held):
			continue
		tabs.append({"id": str(tab["id"]), "title": str(tab.get("title", tab["id"])), "part": part})
	if parts.is_empty():
		_empty_text = NO_TABS_TEXT
	elif tabs.is_empty():
		_empty_text = NO_ACCESS_TEXT


## True when `needed` is empty or `held` contains one of its permissions.
static func allowed(needed: Array, held: Array) -> bool:
	if needed.is_empty():
		return true
	for permission in needed:
		if permission in held:
			return true
	return false


## Builds the heading, the tab buttons and the empty body that tabs fill.
func _ready() -> void:
	add_child(heading("STAFF CONSOLE"))
	var buttons: Array = []
	for tab in tabs:
		buttons.append(button(tab.title.to_upper(), show_tab.bind(tab.id)))
	_tab_row = row(buttons)
	add_child(_tab_row)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	add_child(body)
	if _empty_text != "":
		body.add_child(label(_empty_text, 12, "muted"))


## Shows the first tab, if there is one.
func open_first_tab() -> void:
	if not tabs.is_empty():
		show_tab(tabs[0].id)


## Switches tab and lets its part ask the server for the tab's data. Unknown ids do nothing.
func show_tab(id: String) -> void:
	var tab := _tab(id)
	if tab.is_empty():
		return
	current = id
	say("")
	if body != null:
		clear(body)
	tab.part.staff_open(self)


## Failed replies show the server's message; successful ones go to the parts until one handles it.
func handle_reply(result: Dictionary) -> void:
	if not result.get("ok", false):
		say(str(result.get("message", result.get("error", "That did not work."))))
		return
	for tab in tabs:
		if tab.part.staff_reply(self, result):
			return


## True while the tab with this id is the one shown.
func showing(id: String) -> bool:
	return current == id


## The array under a key, or an empty one if the server sent anything else.
static func list_of(value) -> Array:
	return value if typeof(value) == TYPE_ARRAY else []


## Only dictionaries are rows; anything else in a list is skipped.
static func dict_of(value) -> Dictionary:
	return value if typeof(value) == TYPE_DICTIONARY else {}


func _tab(id: String) -> Dictionary:
	for tab in tabs:
		if tab.id == id:
			return tab
	return {}
