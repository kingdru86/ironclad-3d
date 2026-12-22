extends Control
## A guild crest drawn in code: an iron heater shield with a gold rim and the guild's initials.
## Stands in until guild crest artwork exists; the same guild always looks the same.

var guild_name := ""


func _ready() -> void:
	custom_minimum_size = Vector2(26, 30)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var w := size.x
	var h := size.y
	var shield := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.55), Vector2(w * 0.5, h), Vector2(0, h * 0.55)])
	# A field colour picked from the name, kept dark so the gold reads on it.
	var hue := float(abs(guild_name.hash()) % 360) / 360.0
	draw_colored_polygon(shield, Color.from_hsv(hue, 0.45, 0.32))
	var rim := shield.duplicate()
	rim.append(shield[0])
	draw_polyline(rim, Color("#c9a35a"), 2.0, true)
	var initials := ""
	for word: String in guild_name.split(" ", false):
		initials += word.left(1).to_upper()
	var font := get_theme_default_font()
	var text := initials.left(2)
	var font_size := int(h * 0.42)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2((w - width) * 0.5, h * 0.52), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("#f0d89a"))
