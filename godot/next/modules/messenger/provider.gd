extends RefCounted
## Client side of the messenger: the parent every messenger part plugs into.
##
## The parent owns, and does on its own:
##   - the pop-out messenger (messenger_desktop.gd): the launcher, the buddy-list window frame
##     (menu bar, your name and Online / Away / Invisible, toolbar, status line), the themed
##     window every part's window is built on, and the one polling loop for all windows;
##   - the shared message rules on the client: polls are skipped while too many requests are
##     waiting, windows fit the screen, and everything closes when the session ends.
## With no parts the launcher and the buddy-list frame still open; the frame says that no
## messenger parts are on. Nothing fails.
##
## Parts (sub-modules) list "messenger" as a dependency. When enabled each calls
## `register(id, part)` on the hub it finds with `hub()`, and `unregister(id)` when disabled.
## The messenger calls these optional methods on the parts, and a part without one is skipped:
##   messenger_buddy(buddy, desktop)              add tabs, tools, menus or View switches to the buddy list
##   messenger_refresh(desktop)                   ask the server for fresh data (every LIST_SECONDS and on open)
##   messenger_poll(delta, desktop)               poll the part's open windows
##   messenger_reply(result, desktop)             a server reply arrived
##   messenger_close(desktop)                     the session ended: free the part's windows
##   messenger_open_chat(name, desktop) -> bool   open a private chat (true when this part did)
##   messenger_befriend(name, desktop) -> bool    send a friend request (true when this part did)
##   messenger_chat_tools(window, desktop)        add controls under a private chat window
##   messenger_chat_notice(text, desktop)         show a line of text in every open chat window
##   messenger_page_tick(delta, transport, peer)  keep the built-in Messages page up to date
## Parts never call each other; one part reaches another's work only through the desktop,
## which asks whichever part offers it and does nothing when none does.
##
## The hub is published as Engine metadata "messenger_hub" while this module is enabled.

const META_KEY := "messenger_hub"
## Parts are asked in this order, whatever order they were switched on in, so the buddy list
## always looks the same. A part not listed here comes after these, in the order it registered.
const PART_ORDER: Array[String] = ["messenger-friends", "messenger-im", "messenger-rooms", "messenger-reports"]

## Registered parts as {id: object}.
var parts := {}
## Goes up by one whenever a part comes or goes, so the desktop can rebuild the buddy list.
var revision := 0
## For each hook name, the parts that have it, in PART_ORDER. Rebuilt when a part comes or goes.
var _hooks := {}


## The enabled hub, or null when the messenger module is off or not installed.
static func hub() -> Object:
	return Engine.get_meta(META_KEY) if Engine.has_meta(META_KEY) else null


## Starts the module and publishes the hub for the parts.
func module_enable(_manager) -> bool:
	Engine.set_meta(META_KEY, self)
	return true


## Stops the module. The parts have already been switched off and freed their windows.
func module_disable(_manager) -> bool:
	if Engine.has_meta(META_KEY) and Engine.get_meta(META_KEY) == self:
		Engine.remove_meta(META_KEY)
	parts.clear()
	_changed()
	return true


## A part joins.
func register(id: String, part: Object) -> void:
	parts[id] = part
	_changed()


## A part leaves.
func unregister(id: String) -> void:
	if parts.erase(id):
		_changed()


## The registered parts that have `method`, in PART_ORDER.
func with_hook(method: String) -> Array:
	if not _hooks.has(method):
		var found: Array = []
		for id in _ordered_ids():
			if parts[id].has_method(method):
				found.append(parts[id])
		_hooks[method] = found
	return _hooks[method]


## Called every frame by the app (bootstrap) while the module is on. `open_peer` is the player
## whose chat is showing on the built-in Messages page, or "". The im part does the work.
func tick(delta: float, transport, open_peer: String) -> void:
	for part in with_hook("messenger_page_tick"):
		part.messenger_page_tick(delta, transport, open_peer)


## Part ids: first those in PART_ORDER, then the rest in registration order.
func _ordered_ids() -> Array:
	var ids: Array = []
	for id in PART_ORDER:
		if parts.has(id):
			ids.append(id)
	for id in parts:
		if not id in ids:
			ids.append(id)
	return ids


func _changed() -> void:
	_hooks.clear()
	revision += 1
