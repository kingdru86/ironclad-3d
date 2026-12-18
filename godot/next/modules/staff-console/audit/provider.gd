extends RefCounted
## Staff console part "audit": the Audit log tab, the newest 40 entries (who did what to whom).
## Shown to accounts with "audit.read".

const StaffHub = preload("res://modules/staff-console/provider.gd")
const ID := "staff-console-audit"


## Joins the staff console. Does nothing when the staff console is off.
func module_enable(_manager) -> bool:
	var hub = StaffHub.hub()
	if hub != null:
		hub.register(ID, self)
	return true


## Leaves the staff console. Pages opened from now on have no Audit log tab.
func module_disable(_manager) -> bool:
	var hub = StaffHub.hub()
	if hub != null:
		hub.unregister(ID)
	return true

func staff_tab() -> Dictionary:
	return {"id": "audit", "title": "Audit", "permissions": ["audit.read"]}


func staff_open(page) -> void:
	page.ask("/v1/admin/audit?limit=40", {}, HTTPClient.METHOD_GET)


func staff_reply(page, result: Dictionary) -> bool:
	if not str(result.get("path", "")).begins_with("/v1/admin/audit"):
		return false
	if page.showing("audit"):
		_draw_audit(page, page.list_of(result.get("entries")))
	return true


func _draw_audit(page, entries: Array) -> void:
	page.clear(page.body)
	for raw in entries:
		var entry: Dictionary = page.dict_of(raw)
		var line := "%s  %s  %s" % [str(entry.get("actor", "")), str(entry.get("action", "")), str(entry.get("target", ""))]
		var text: Label = page.label(line, 12)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		page.body.add_child(text)
	if entries.is_empty():
		page.body.add_child(page.label("The audit log is empty.", 12, "muted"))
