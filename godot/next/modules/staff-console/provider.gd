extends RefCounted
## Client side of the staff console: supplies the page slot "page.staff". The console only
## shows buttons for the staff routes the server already offers (accounts, audit log, reports,
## modules); the server checks every permission, so a player without staff rights simply
## receives "You do not have permission" replies.

const StaffPage = preload("res://modules/staff-console/staff_page.gd")


## Registers the page slot "page.staff".
func module_enable(manager) -> bool:
	return manager.register_ui("staff-console", "page.staff", build_page)


## The module manager removes the slot itself; there is nothing else to undo.
func module_disable(_manager) -> bool:
	return true


## Builds the console page for the dashboard context.
func build_page(context: Dictionary):
	var page = StaffPage.new()
	page.start(context, "/v1/")
	page.show_tab("accounts")
	return page
