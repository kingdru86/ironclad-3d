extends "res://scripts/module_page.gd"
## The staff console: four tabs (Accounts, Audit log, Reports, Modules) that call the server's
## existing staff routes. This page only displays what the server returns and sends the
## requested change; the server decides who is allowed to do what and records every change in
## the audit log. Replies that are not dictionaries or lists are ignored.

const TABS := ["accounts", "audit", "reports", "modules"]
## Levels an administrator may assign (the server rejects reserved levels).
const LEVELS := {"Player": 10, "Staff": 20, "Moderator": 30}

var _tab := "accounts"
var _body: VBoxContainer
var _filter: LineEdit
var _accounts: Array = []


## Builds the heading, the tab buttons and the empty body that tabs fill.
func _ready() -> void:
	add_child(heading("STAFF CONSOLE"))
	var tabs: Array = []
	for id in TABS:
		tabs.append(button(id.to_upper(), show_tab.bind(id)))
	add_child(row(tabs))
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 6)
	add_child(_body)


## Switches tab and asks the server for that tab's data.
func show_tab(id: String) -> void:
	if id not in TABS:
		return
	_tab = id
	say("")
	if _body != null:
		clear(_body)
	match id:
		"accounts":
			ask("/v1/admin/accounts", {}, HTTPClient.METHOD_GET)
		"audit":
			ask("/v1/admin/audit?limit=40", {}, HTTPClient.METHOD_GET)
		"reports":
			ask("/v1/messages/reports", {}, HTTPClient.METHOD_GET)
			ask("/v1/activity/reports", {}, HTTPClient.METHOD_GET)
		"modules":
			ask("/v1/admin/modules", {}, HTTPClient.METHOD_GET)


## Draws a reply into the tab it belongs to. Failed replies show the server's message.
func handle_reply(result: Dictionary) -> void:
	if not result.get("ok", false):
		say(str(result.get("message", result.get("error", "That did not work."))))
		return
	var path := str(result.get("path", ""))
	if path == "/v1/admin/accounts" and _tab == "accounts":
		_accounts = _list(result.get("accounts"))
		_draw_accounts()
	elif path.begins_with("/v1/admin/audit") and _tab == "audit":
		_draw_audit(_list(result.get("entries")))
	elif path == "/v1/messages/reports" and _tab == "reports":
		_draw_reports("MESSAGE REPORTS", _list(result.get("reports")), false)
	elif path == "/v1/activity/reports" and _tab == "reports":
		_draw_reports("POST REPORTS", _list(result.get("reports")), true)
	elif path == "/v1/admin/modules" and _tab == "modules":
		_draw_modules(_list(result.get("modules")))
	elif path == "/v1/admin/account/level":
		say("Level changed.")
		show_tab("accounts")
	elif path == "/v1/admin/modules":
		show_tab("modules")
	elif path == "/v1/activity/reports/resolve":
		say("Report closed.")
		show_tab("reports")


## The array under a key, or an empty one if the server sent anything else.
func _list(value) -> Array:
	return value if typeof(value) == TYPE_ARRAY else []


## Only dictionaries are rows; anything else in a list is skipped.
func _dict(value) -> Dictionary:
	return value if typeof(value) == TYPE_DICTIONARY else {}


func _draw_accounts() -> void:
	clear(_body)
	_filter = field("Search by name")
	_filter.text_changed.connect(func(_text): _draw_account_rows())
	_body.add_child(_filter)
	_draw_account_rows()


## Draws the accounts whose name contains the search text (at most 40 rows).
func _draw_account_rows() -> void:
	for child in _body.get_children():
		if child != _filter:
			child.queue_free()
	var needle := _filter.text.strip_edges().to_lower()
	var shown := 0
	for raw in _accounts:
		var account := _dict(raw)
		var name := str(account.get("username", account.get("display_name", "")))
		if name == "" or (needle != "" and not name.to_lower().contains(needle)):
			continue
		shown += 1
		if shown > 40:
			break
		var items: Array = [label("%s  (level %d)" % [name, int(account.get("user_level", 0))], 13)]
		var user_id := str(account.get("user_id", account.get("id", "")))
		for level_name in LEVELS:
			items.append(button(level_name.to_upper(), func(): ask("/v1/admin/account/level", {"user_id": user_id, "user_level": LEVELS[level_name]})))
		_body.add_child(row(items))
	if shown == 0:
		_body.add_child(label("No accounts match.", 12, "muted"))


func _draw_audit(entries: Array) -> void:
	clear(_body)
	for raw in entries:
		var entry := _dict(raw)
		var line := "%s  %s  %s" % [str(entry.get("actor", "")), str(entry.get("action", "")), str(entry.get("target", ""))]
		var text := label(line, 12)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(text)
	if entries.is_empty():
		_body.add_child(label("The audit log is empty.", 12, "muted"))


## Adds one titled group of reports. Post reports can be closed here, optionally removing the post.
func _draw_reports(title: String, reports: Array, resolvable: bool) -> void:
	_body.add_child(section(title))
	for raw in reports:
		var report := _dict(raw)
		var who := str(report.get("accused", report.get("author", "")))
		var text := label("%s: %s" % [who, str(report.get("reason", ""))], 12)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(text)
		if resolvable:
			var id := str(report.get("id", ""))
			_body.add_child(row([
				button("DISMISS", func(): ask("/v1/activity/reports/resolve", {"report_id": id})),
				button("REMOVE CONTENT", func(): ask("/v1/activity/reports/resolve", {"report_id": id, "remove_content": true})),
			]))
	if reports.is_empty():
		_body.add_child(label("No open reports.", 12, "muted"))


func _draw_modules(modules: Array) -> void:
	clear(_body)
	for raw in modules:
		var module := _dict(raw)
		var id := str(module.get("id", ""))
		if id == "":
			continue
		var enabled: bool = str(module.get("state", "")) == "enabled"
		_body.add_child(row([
			label("%s  (%s)" % [id, "on" if enabled else "off"], 13),
			button("TURN OFF" if enabled else "TURN ON", func(): ask("/v1/admin/modules", {"id": id, "enabled": not enabled})),
		]))
