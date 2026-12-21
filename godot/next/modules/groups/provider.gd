extends RefCounted
## Client side of groups: supplies the Groups page of the community dashboard.
## Without this module, or without the server module, the Groups button shows a short notice.

const GroupsPage = preload("res://modules/groups/groups_page.gd")


## Registers the dashboard page slot "page.groups".
func module_enable(manager) -> bool:
	return manager.register_ui("groups", "page.groups", build_page)


## The module manager removes the slot itself; there is nothing else to undo.
func module_disable(_manager) -> bool:
	return true


## Builds the page for the dashboard context.
func build_page(context: Dictionary):
	var page = GroupsPage.new()
	page.start(context, "/v1/groups/")
	page.refresh()
	return page
