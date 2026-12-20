extends Control
## A life or mana orb, Diablo style: a dark glass ball whose coloured liquid drains from the top
## as `value` falls from 1 to 0. It draws at whatever `diameter` it is given; the ornate frame
## art can be laid over it later.

var title := "HP"
var tint := Color.WHITE
var value := 1.0
var diameter := 64.0

const STEPS := 64


func _ready():
	custom_minimum_size = Vector2(diameter, diameter)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_diameter(new_diameter: float) -> void:
	diameter = new_diameter
	custom_minimum_size = Vector2(diameter, diameter)
	size = custom_minimum_size
	queue_redraw()


func _draw():
	var radius := diameter * 0.5
	var center := Vector2(radius, radius)
	draw_circle(center, radius, Color("#1a1410"))
	draw_arc(center, radius - 2.0, 0.0, TAU, STEPS, Color("#8a6a3a"), 3.0, true)
	var inner := radius * 0.84
	draw_circle(center, inner, tint.darkened(0.82))
	var level := clampf(value, 0.0, 1.0)
	if level > 0.0:
		# The liquid: the part of the inner circle below the surface line, its top flattened.
		var surface := center.y + inner - 2.0 * inner * level
		var points := PackedVector2Array()
		for step in STEPS:
			var angle := TAU * step / STEPS
			var point := center + Vector2(cos(angle), sin(angle)) * inner
			point.y = maxf(point.y, surface)
			points.append(point)
		draw_colored_polygon(points, tint.darkened(0.15))
		draw_line(Vector2(center.x - sqrt(maxf(inner * inner - pow(surface - center.y, 2.0), 0.0)), surface),
			Vector2(center.x + sqrt(maxf(inner * inner - pow(surface - center.y, 2.0), 0.0)), surface), tint.lightened(0.35), 2.0, true)
	# A glint across the glass.
	draw_arc(center + Vector2(-inner * 0.18, -inner * 0.18), inner * 0.62, PI * 1.05, PI * 1.45, 16, Color(1, 1, 1, 0.35), maxf(diameter * 0.035, 2.0), true)
	var font := ThemeDB.fallback_font
	var font_size := int(maxf(diameter * 0.17, 12.0))
	var baseline := radius + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	draw_string_outline(font, Vector2(0, baseline), title, HORIZONTAL_ALIGNMENT_CENTER, diameter, font_size, 4, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(0, baseline), title, HORIZONTAL_ALIGNMENT_CENTER, diameter, font_size, Color.WHITE)
