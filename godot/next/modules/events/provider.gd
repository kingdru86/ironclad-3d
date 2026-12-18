extends RefCounted
## Client side of community events: supplies the Events page of the community dashboard.
## Without this module, or without the server module, the Events button shows a short notice.

const EventsPage = preload("res://modules/events/events_page.gd")


## Registers the dashboard page slot "page.events".
func module_enable(manager) -> bool:
	return manager.register_ui("events", "page.events", build_page)


## The module manager removes the slot itself; there is nothing else to undo.
func module_disable(_manager) -> bool:
	return true


## Builds the page for the dashboard context.
func build_page(context: Dictionary):
	var page = EventsPage.new()
	page.start(context, "/v1/events/")
	page.refresh()
	return page
