extends RefCounted
## Client side of community events: supplies the Events page of the community dashboard.
## Without this module, or without the server module, the Events button shows a short notice.

const EventsPage = preload("res://modules/events/events_page.gd")
const RailSection := preload("res://scripts/screens/rail_section.gd")
## How many upcoming events the Home panel lists.
const RAIL_EVENTS := 3


## Registers the dashboard page slot "page.events" and the Home panel "hub.rail.events".
func module_enable(manager) -> bool:
	return manager.register_ui("events", "page.events", build_page) and manager.register_ui("events", "hub.rail.events", build_rail)


## UPCOMING EVENTS on the community Home: the next few, soonest first; each opens the Events page.
func build_rail(context: Dictionary) -> Control:
	var section := RailSection.make("UPCOMING EVENTS", "/v1/events/list", context, func(reply: Dictionary, box) -> void:
		var events: Array = reply.get("events", []) if reply.get("events") is Array else []
		if events.is_empty():
			box.row_label("Nothing planned yet.", 12, "muted")
		var open: Variant = context.get("navigation", {}).get("EVENTS") if context.get("navigation") is Dictionary else null
		for event: Variant in events.slice(0, RAIL_EVENTS):
			if event is Dictionary:
				var when := Time.get_datetime_string_from_unix_time(int(event.get("starts_at", 0)) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60, true).substr(5, 11)
				var row: Button = box.row_button("%s  %s  (%d going)" % [when, str(event.get("title", "")), int(event.get("going", 0))], func(): if open is Callable: open.call())
				row.name = "UpcomingEvent")
	section.name = "UpcomingEvents"
	return section


## The module manager removes the slot itself; there is nothing else to undo.
func module_disable(_manager) -> bool:
	return true


## Builds the page for the dashboard context.
func build_page(context: Dictionary):
	var page = EventsPage.new()
	page.start(context, "/v1/events/")
	page.refresh()
	return page
