extends RefCounted
## Staff console part "modules": the Modules tab, every server module with its state and a button
## to turn it on or off. Shown to accounts with "server.manage".

const StaffHub = preload("res://modules/staff-console/provider.gd")
const ID := "staff-console-modules"


## Joins the staff console. Does nothing when the staff console is off.
func module_enable(_manager) -> bool:
	var hub = StaffHub.hub()
	if hub != null:
		hub.register(ID, self)
	return true


## Leaves the staff console. Pages opened from now on have no Modules tab.
func module_disable(_manager) -> bool:
	var hub = StaffHub.hub()
	if hub != null:
		hub.unregister(ID)
	return true

func staff_tab() -> Dictionary:
	return {"id": "modules", "title": "Modules", "permissions": ["server.manage"]}


func staff_open(page) -> void:
	page.ask("/v1/admin/modules", {}, HTTPClient.METHOD_GET)


func staff_reply(page, result: Dictionary) -> bool:
	if str(result.get("path", "")) != "/v1/admin/modules":
		return false
	# The list reply and the reply to a change both carry the list. On another tab, a change
	# brings the player back to this one.
	if page.showing("modules"):
		_draw_modules(page, page.list_of(result.get("modules")))
	else:
		page.show_tab("modules")
	return true


func _draw_modules(page, modules: Array) -> void:
	page.clear(page.body)
	for raw in modules:
		var module: Dictionary = page.dict_of(raw)
		var id := str(module.get("id", ""))
		if id == "":
			continue
		var enabled: bool = str(module.get("state", "")) == "enabled"
		page.body.add_child(page.row([
			page.label("%s  (%s)" % [id, "on" if enabled else "off"], 13),
			page.button("TURN OFF" if enabled else "TURN ON", func(): page.ask("/v1/admin/modules", {"id": id, "enabled": not enabled})),
		]))
