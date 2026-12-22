extends RefCounted
## Server status (client): the SERVER panel on the community Home ("hub.rail.status"): online or
## in maintenance, how many are playing in each game version, and the maintenance notice.
## Everything comes from the server's `server-status` module.

const RailSection := preload("res://scripts/screens/rail_section.gd")


func module_enable(manager) -> bool:
	return manager.register_ui("server-status", "hub.rail.status", build_rail)


func module_disable(_manager) -> bool:
	return true


func build_rail(context: Dictionary) -> Control:
	var section := RailSection.make("SERVER", "/v1/status/summary", context, draw)
	section.name = "ServerStatus"
	return section


## The panel's rows from a summary reply.
static func draw(reply: Dictionary, section) -> void:
	var down: bool = str(reply.get("status", "")) == "maintenance"
	var state: Label = section.row_label("● " + ("Maintenance" if down else "Online"), 13, "text")
	state.name = "ServerState"
	state.add_theme_color_override("font_color", Color("#ff8a3d") if down else Color("#5fbf6a"))
	var population: Variant = reply.get("population")
	if population is Dictionary:
		var worlds: Variant = population.get("worlds", {})
		var parts: Array = []
		if worlds is Dictionary:
			for world: Variant in worlds:
				parts.append("%s %d" % [str(world), int(worlds[world])])
		var playing: Label = section.row_label("%d playing" % int(population.get("total", 0)) + ("  (" + " · ".join(parts) + ")" if not parts.is_empty() else ""), 12, "text")
		playing.name = "ServerPopulation"
	var notice: Variant = reply.get("maintenance")
	if notice is Dictionary:
		var when := Time.get_datetime_string_from_unix_time(int(notice.get("starts_at", 0)) + _utc_offset_seconds(), true)
		var line: Label = section.row_label("⚠ %s\n%s" % [str(notice.get("message", "")), when.left(16)], 12, "title")
		line.name = "MaintenanceNotice"


static func _utc_offset_seconds() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60
