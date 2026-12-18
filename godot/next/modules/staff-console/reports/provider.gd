extends RefCounted
## Staff console part "reports": the Reports tab with message reports (from the messenger) and
## post reports (from the activity center). Message reports can be closed; post reports can be
## dismissed or have the post removed. Closing a message report does not change the message.
## Shown to accounts with "content.moderate" or "reports.review".

const StaffHub = preload("res://modules/staff-console/provider.gd")
const ID := "staff-console-reports"


## Joins the staff console. Does nothing when the staff console is off.
func module_enable(_manager) -> bool:
	var hub = StaffHub.hub()
	if hub != null:
		hub.register(ID, self)
	return true


## Leaves the staff console. Pages opened from now on have no Reports tab.
func module_disable(_manager) -> bool:
	var hub = StaffHub.hub()
	if hub != null:
		hub.unregister(ID)
	return true

func staff_tab() -> Dictionary:
	return {"id": "reports", "title": "Reports", "permissions": ["content.moderate", "reports.review"]}


func staff_open(page) -> void:
	page.ask("/v1/messages/reports", {}, HTTPClient.METHOD_GET)
	page.ask("/v1/activity/reports", {}, HTTPClient.METHOD_GET)


func staff_reply(page, result: Dictionary) -> bool:
	var path := str(result.get("path", ""))
	if path == "/v1/messages/reports":
		if page.showing("reports"):
			_draw_reports(page, "MESSAGE REPORTS", page.list_of(result.get("reports")), false)
		return true
	if path == "/v1/activity/reports":
		if page.showing("reports"):
			_draw_reports(page, "POST REPORTS", page.list_of(result.get("reports")), true)
		return true
	if path == "/v1/activity/reports/resolve" or path == "/v1/messages/reports/resolve":
		page.say("Report closed.")
		page.show_tab("reports")
		return true
	return false


## Adds one titled group of reports.
func _draw_reports(page, title: String, reports: Array, resolvable: bool) -> void:
	page.body.add_child(page.section(title))
	for raw in reports:
		var report: Dictionary = page.dict_of(raw)
		var who := str(report.get("accused", report.get("author", "")))
		var text: Label = page.label("%s: %s" % [who, str(report.get("reason", ""))], 12)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		page.body.add_child(text)
		var id := str(report.get("id", ""))
		if resolvable:
			page.body.add_child(page.row([
				page.button("DISMISS", func(): page.ask("/v1/activity/reports/resolve", {"report_id": id})),
				page.button("REMOVE CONTENT", func(): page.ask("/v1/activity/reports/resolve", {"report_id": id, "remove_content": true})),
			]))
		else:
			page.body.add_child(page.row([page.button("CLOSE REPORT", func(): page.ask("/v1/messages/reports/resolve", {"report_id": id}))]))
	if reports.is_empty():
		page.body.add_child(page.label("No open reports.", 12, "muted"))
