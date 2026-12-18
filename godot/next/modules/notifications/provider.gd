extends RefCounted
## Client side of notifications: the parent every notifications part plugs into.
##
## The parent owns, and does on its own:
##   - the store: the player's latest list, the unread count and the muted kinds, taken from
##     each /v1/notifications/list reply and emptied when the player signs out;
##   - the read state requests: ask for the list, mark read, clear, and save the muted kinds.
## With no parts nothing is shown and nothing is asked for; the dashboard's Notifications
## button falls back to its plain page.
##
## Parts (sub-modules) list "notifications" as a dependency. When enabled each calls
## `register(id, part)` on the hub it finds with `hub()`, and `unregister(id)` when disabled.
## The parent calls these optional methods on the parts, and a part without one is skipped:
##   notifications_tick(delta, app, hub)            every frame (signed in or not)
##   notifications_reply(result, hub)               a /v1/notifications/ reply arrived
##   notifications_open_panel(hub) -> bool          show the list (true when this part did)
##   notifications_settings(container, hub)         add settings controls under the list
##   notifications_open_entry(item, hub) -> bool    go where an entry points (true when handled)
## Parts never call each other; they reach shared work through the hub, and listen to
## `changed` to redraw when the store changes.
##
## The hub is published as Engine metadata "notifications_hub" while this module is enabled.

signal changed

const META_KEY := "notifications_hub"
const LIST_PATH := "/v1/notifications/list"
## Parts are asked in this order, whatever order they were switched on in.
const PART_ORDER: Array[String] = ["notifications-delivery", "notifications-bell", "notifications-rules"]

## The latest list (newest first), as the server sent it; entries that are not dictionaries are kept
## out by the parts that draw them.
var items: Array = []
## Kinds the player switched off.
var muted: Array = []
var unread := 0
## The app, known from the first tick; null before that.
var app
## Registered parts as {id: object}.
var parts := {}
var _hooks := {}


## The enabled hub, or null when the notifications module is off or not installed.
static func hub() -> Object:
	return Engine.get_meta(META_KEY) if Engine.has_meta(META_KEY) else null


## Starts the module and publishes the hub for the parts.
func module_enable(_manager) -> bool:
	Engine.set_meta(META_KEY, self)
	return true


## Stops the module. The parts have already been switched off and removed what they showed.
func module_disable(_manager) -> bool:
	if Engine.has_meta(META_KEY) and Engine.get_meta(META_KEY) == self:
		Engine.remove_meta(META_KEY)
	parts.clear()
	_hooks.clear()
	_forget()
	app = null
	return true


## A part joins.
func register(id: String, part: Object) -> void:
	parts[id] = part
	_hooks.clear()


## A part leaves.
func unregister(id: String) -> void:
	parts.erase(id)
	_hooks.clear()


## The registered parts that have `method`, in PART_ORDER.
func with_hook(method: String) -> Array:
	if not _hooks.has(method):
		var found: Array = []
		for id in PART_ORDER:
			if parts.has(id) and parts[id].has_method(method):
				found.append(parts[id])
		for id in parts:
			if not id in PART_ORDER and parts[id].has_method(method):
				found.append(parts[id])
		_hooks[method] = found
	return _hooks[method]


## True while a player is signed in.
func signed_in() -> bool:
	return app != null and app.remote_auth != null and not app.remote_auth.session_token.is_empty()


## Called every frame by the app. The store is emptied when the player signs out.
func app_tick(delta: float, owner_app) -> void:
	app = owner_app
	if not signed_in() and (not items.is_empty() or unread != 0 or not muted.is_empty()):
		_forget()
	for part in with_hook("notifications_tick"):
		part.notifications_tick(delta, app, self)


## Called by the app with every server reply. Only /v1/notifications/ replies are used: a list
## reply fills the store, and every one is passed on to the parts.
func app_reply(result: Dictionary, owner_app) -> void:
	app = owner_app
	var path := str(result.get("path", ""))
	if not path.begins_with("/v1/notifications/"):
		return
	if path == LIST_PATH and result.get("ok", false):
		items = result["notifications"] if typeof(result.get("notifications")) == TYPE_ARRAY else []
		muted = result["muted"] if typeof(result.get("muted")) == TYPE_ARRAY else []
		unread = int(result.get("unread", 0))
		changed.emit()
	for part in with_hook("notifications_reply"):
		part.notifications_reply(result, self)


## Opens the list (the dashboard's Notifications button calls this). Returns false when no
## part can show it, so the caller can show something else.
func open_panel() -> bool:
	for part in with_hook("notifications_open_panel"):
		if part.notifications_open_panel(self):
			return true
	return false


## Lets the parts add settings controls (for example the per-kind switches) to `container`.
func add_settings(container: Control) -> void:
	for part in with_hook("notifications_settings"):
		part.notifications_settings(container, self)


## An entry was chosen: marks it read if it is not, then lets a part go where it points.
func open_entry(item: Dictionary) -> void:
	if not bool(item.get("read", false)):
		mark_read([int(item.get("id", 0))])
	for part in with_hook("notifications_open_entry"):
		if part.notifications_open_entry(item, self):
			return


## Asks the server for the current list.
func request_list() -> void:
	if app != null:
		app.remote_auth.call_module(LIST_PATH, {}, HTTPClient.METHOD_GET)


## Marks the entries with these ids read; with no ids, every entry.
func mark_read(ids: Array = []) -> void:
	if app != null:
		app.remote_auth.call_module("/v1/notifications/read", {"ids": ids} if not ids.is_empty() else {"all": true})


## Deletes every entry.
func clear_all() -> void:
	if app != null:
		app.remote_auth.call_module("/v1/notifications/clear", {"all": true})


## Saves which kinds the player does not want to receive.
func set_muted(kinds: Array) -> void:
	if app != null:
		app.remote_auth.call_module("/v1/notifications/settings", {"muted": kinds})


func _forget() -> void:
	items = []
	muted = []
	unread = 0
	changed.emit()
