extends SceneTree
## The staff console family: the parent's page works alone, each tab part works with only the
## parent, a part without its parent does nothing, the permission gate shows only the tabs an
## account may use, and the module manager starts the parts after the parent.

const Hub = preload("res://modules/staff-console/provider.gd")
const PARTS := ["staff-console-accounts", "staff-console-audit", "staff-console-reports", "staff-console-modules"]

var failures := 0


class FakeTransport extends RefCounted:
	signal completed(result: Dictionary)
	var calls: Array = []
	func call_module(path: String, body: Dictionary = {}, _method := 2) -> void:
		calls.append([path, body])


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	call_deferred("verify")


func part_script(id: String) -> GDScript:
	return load("res://modules/staff-console/%s/provider.gd" % id.trim_prefix("staff-console-"))


## Starts the parent and the named parts. Returns {id: part}; the parent is under "hub".
func start(ids: Array) -> Dictionary:
	var hub = Hub.new()
	hub.module_enable(null)
	var started := {"hub": hub}
	for id in PARTS:
		if id in ids:
			started[id] = part_script(id).new()
			started[id].module_enable(null)
	return started


func stop(started: Dictionary) -> void:
	for id in PARTS:
		if started.has(id):
			started[id].module_disable(null)
	started.hub.module_disable(null)


func open(started: Dictionary, account = {}) -> Array:
	var transport := FakeTransport.new()
	var page = started.hub.build_page({"transport": transport, "appearance": load("res://scripts/appearance_service.gd").new(), "account": account})
	root.add_child(page)
	return [page, transport]


func titles(page) -> Array:
	return page.tabs.map(func(tab): return tab.title)


func texts(node: Node) -> String:
	var found := ""
	for child in node.find_children("*", "Label", true, false):
		found += child.text + "\n"
	return found


func verify() -> void:
	# A part whose parent is missing does nothing and does not fail.
	for id in PARTS:
		var orphan = part_script(id).new()
		check(orphan.module_enable(null) and orphan.module_disable(null), "%s without its parent starts and stops quietly" % id)

	# The parent alone: a page that says there are no tools, and asks for nothing.
	var started := start([])
	var opened := open(started)
	await process_frame
	check(opened[0].tabs.is_empty() and texts(opened[0]).contains("No staff tools"), "the parent alone shows an empty console")
	check(opened[1].calls.is_empty(), "and asks the server for nothing")
	opened[0].queue_free()
	stop(started)

	# Each part with only the parent: its tab, opened at once, asking for its own data.
	var first_calls := {"staff-console-accounts": "/v1/admin/accounts", "staff-console-audit": "/v1/admin/audit?limit=40", "staff-console-reports": "/v1/messages/reports", "staff-console-modules": "/v1/admin/modules"}
	for id in PARTS:
		started = start([id])
		opened = open(started)
		await process_frame
		check(opened[0].tabs.size() == 1 and opened[1].calls.size() > 0 and opened[1].calls[0][0] == first_calls[id], "%s alone: one tab that asks for its data" % id)
		opened[0].queue_free()
		stop(started)

	# All parts: the original order. The gate hides what an account cannot use.
	started = start(PARTS)
	opened = open(started)
	check(titles(opened[0]) == ["Accounts", "Audit", "Reports", "Modules"], "all four tabs, in the original order: %s" % str(titles(opened[0])))
	opened[0].queue_free()
	opened = open(started, {"permissions": ["audit.read"]})
	await process_frame
	check(titles(opened[0]) == ["Audit"] and opened[1].calls[0][0] == "/v1/admin/audit?limit=40", "an auditor sees only the audit log, opened first")
	opened[0].queue_free()
	opened = open(started, {"permissions": ["content.moderate", "accounts.read"]})
	check(titles(opened[0]) == ["Accounts", "Reports"], "a moderator with account access sees those two")
	opened[0].queue_free()
	opened = open(started, {"permissions": []})
	await process_frame
	check(opened[0].tabs.is_empty() and texts(opened[0]).contains("no staff tools"), "an account without staff permissions sees no tabs")
	opened[0].queue_free()
	stop(started)

	# The module manager: parts start after the parent and must stop before it.
	var manager = load("res://scripts/module_manager.gd").new()
	var stubs := {}
	for id in ["core-auth", "core-social", "core-world"]:
		stubs[id] = RefCounted.new()
	manager.initialize_catalog("res://modules/modules.json", stubs)
	var running: bool = manager.get_state("staff-console") == "enabled"
	for id in PARTS:
		running = running and manager.get_state(id) == "enabled"
	check(running and Hub.hub() != null and Hub.hub().parts.size() == 4, "the parent and all four parts start and register")
	check(manager.has_ui("page.staff"), "the page slot is offered")
	check(not manager.disable("staff-console"), "the parent cannot stop while parts run")
	var live = Hub.hub()
	for id in PARTS:
		manager.disable(id)
	check(live.parts.is_empty() and manager.disable("staff-console") and not manager.has_ui("page.staff"), "parts stop first, then the parent and its page")
	var ids: Array = manager.modules.keys()
	ids.reverse()
	for id in ids:
		if manager.get_state(id) == "enabled" and not str(id).begins_with("core-"):
			manager.disable(id)
	await process_frame
	print("Staff console family: %d failures" % failures)
	quit(1 if failures > 0 else 0)
