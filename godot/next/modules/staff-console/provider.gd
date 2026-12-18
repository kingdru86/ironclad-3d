extends RefCounted
## Client side of the staff console: the parent every staff tab plugs into. It supplies the page
## slot "page.staff": the heading, the tab buttons, the status line and the permission gate.
## The server checks every permission on every request; the gate only hides the tabs the signed-in
## account cannot use, when the account's permissions are known. With no parts the page says that
## no staff tools are switched on.
##
## Parts (sub-modules) list "staff-console" as a dependency. When enabled each calls
## `register(id, part)` on the hub it finds with `hub()`, and `unregister(id)` when disabled.
## The page calls these methods on the parts:
##   staff_tab() -> {"id", "title", "permissions"}  the tab; any one of `permissions` lets an
##                                                  account see it ([] = everyone who opens the console)
##   staff_open(page)                               the tab was chosen: ask the server for its data
##   staff_reply(page, result) -> bool              a successful reply arrived; true when it was handled
## Parts never call each other.
##
## The hub is published as Engine metadata "staff_console_hub" while this module is enabled.

const StaffPage = preload("res://modules/staff-console/staff_page.gd")
const META_KEY := "staff_console_hub"
## Tabs appear in this order, whatever order the parts were switched on in.
const PART_ORDER: Array[String] = ["staff-console-accounts", "staff-console-audit", "staff-console-reports", "staff-console-modules"]

## Registered parts as {id: object}.
var parts := {}


## The enabled hub, or null when the staff console is off or not installed.
static func hub() -> Object:
	return Engine.get_meta(META_KEY) if Engine.has_meta(META_KEY) else null


## Publishes the hub and registers the page slot "page.staff".
func module_enable(manager) -> bool:
	Engine.set_meta(META_KEY, self)
	if manager == null:
		return true
	return manager.register_ui("staff-console", "page.staff", build_page)


## The module manager removes the slot itself; the hub is withdrawn.
func module_disable(_manager) -> bool:
	if Engine.has_meta(META_KEY) and Engine.get_meta(META_KEY) == self:
		Engine.remove_meta(META_KEY)
	parts.clear()
	return true


## A part joins.
func register(id: String, part: Object) -> void:
	parts[id] = part


## A part leaves. Pages already open keep the tabs they were built with until they close.
func unregister(id: String) -> void:
	parts.erase(id)


## The registered parts, in PART_ORDER, then any others in registration order.
func ordered_parts() -> Array:
	var found: Array = []
	for id in PART_ORDER:
		if parts.has(id):
			found.append(parts[id])
	for id in parts:
		if not id in PART_ORDER:
			found.append(parts[id])
	return found


## Builds the console page for the dashboard context, opened on the first tab it shows.
func build_page(context: Dictionary):
	var page = StaffPage.new()
	page.start(context, "/v1/")
	page.setup(ordered_parts(), context.get("account", {}))
	page.open_first_tab()
	return page
