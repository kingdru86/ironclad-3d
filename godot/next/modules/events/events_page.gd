extends "res://scripts/module_page.gd"
## The Events page: upcoming events with going / maybe / no buttons, and a form to schedule one.
## The start time is typed as "hours from now", so there is no date picker to get wrong on a
## phone. The server checks the time, the limits and who may see or cancel an event.

var _list: VBoxContainer
var _title_field: LineEdit
var _description_field: LineEdit
var _hours_field: LineEdit
var _friends_only: CheckBox


## Builds the static parts (title, empty list, create form).
func _ready() -> void:
	add_child(heading("EVENTS"))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	add_child(_list)
	add_child(section("SCHEDULE AN EVENT"))
	_title_field = field("Title")
	add_child(_title_field)
	_description_field = field("Description (optional)")
	add_child(_description_field)
	_hours_field = field("Starts in how many hours? (for example 2 or 24)")
	add_child(_hours_field)
	_friends_only = CheckBox.new()
	_friends_only.text = "Friends only"
	add_child(_friends_only)
	add_child(button("CREATE EVENT", _create))


## Asks the server for the upcoming events.
func refresh() -> void:
	ask("/v1/events/list", {}, HTTPClient.METHOD_GET)


## Draws the list, or refreshes after a change.
func handle_reply(result: Dictionary) -> void:
	if not result.get("ok", false):
		say(str(result.get("message", result.get("error", "That did not work."))))
		return
	if str(result.get("path", "")) == "/v1/events/list":
		_show_events(result["events"] if typeof(result.get("events")) == TYPE_ARRAY else [])
	else:
		say("Done.")
		refresh()


## Rebuilds the event list.
func _show_events(events: Array) -> void:
	clear(_list)
	if events.is_empty():
		_list.add_child(label("No upcoming events. Schedule one below.", 12, "muted"))
	for event in events:
		if typeof(event) != TYPE_DICTIONARY:
			continue
		_list.add_child(_event_card(event))


## One event: title, local start time, who is coming, and the answer buttons.
func _event_card(event: Dictionary) -> VBoxContainer:
	var card := VBoxContainer.new()
	card.add_child(section(str(event.get("title", ""))))
	var details := "%s   by %s   %d going, %d maybe" % [_local_time(float(event.get("starts_at", 0))), str(event.get("owner", "")), int(event.get("going", 0)), int(event.get("maybe", 0))]
	card.add_child(label(details, 12, "muted"))
	if str(event.get("description", "")) != "":
		card.add_child(label(str(event.get("description", "")), 12))
	var mine := str(event.get("mine", ""))
	var buttons: Array = []
	for answer in ["going", "maybe", "no"]:
		var text: String = ("✓ " if mine == answer else "") + answer.to_upper()
		buttons.append(button(text, func(): ask("/v1/events/answer", {"id": event["id"], "answer": answer})))
	if bool(event.get("is_owner", false)):
		buttons.append(button("CANCEL EVENT", func(): ask("/v1/events/cancel", {"id": event["id"]})))
	card.add_child(row(buttons))
	return card


## Sends the create form. The start time must be a number of hours.
func _create() -> void:
	if not _hours_field.text.strip_edges().is_valid_float():
		say("Type the number of hours until the event starts.")
		return
	var starts := Time.get_unix_time_from_system() + float(_hours_field.text) * 3600.0
	ask("/v1/events/create", {"title": _title_field.text, "description": _description_field.text, "starts_at": starts, "visibility": "friends" if _friends_only.button_pressed else "public"})
	_title_field.text = ""
	_description_field.text = ""


## "2026-12-18 19:30" in the player's own time zone.
func _local_time(unix: float) -> String:
	var offset := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var text := Time.get_datetime_string_from_unix_time(int(unix) + offset, true)
	return text.left(16)
