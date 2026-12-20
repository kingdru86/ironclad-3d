extends Control

var title := "HP"
var tint := Color.WHITE
var value := 1.0

func _ready():
	custom_minimum_size=Vector2(64,64)
	mouse_filter=Control.MOUSE_FILTER_IGNORE

func _draw():
	var center=Vector2(32,32)
	draw_circle(center,31,Color("#07121e"))
	draw_circle(center,27,Color("#183149"))
	draw_arc(center,24,-PI/2,-PI/2+TAU*value,48,tint,7.0,true)
	draw_circle(center,17,tint.darkened(0.55))
	var font := ThemeDB.fallback_font
	var size := 14
	var baseline := 32.0 + (font.get_ascent(size) - font.get_descent(size)) * 0.5
	draw_string(font,Vector2(0,baseline),title,HORIZONTAL_ALIGNMENT_CENTER,64,size,Color.WHITE)
