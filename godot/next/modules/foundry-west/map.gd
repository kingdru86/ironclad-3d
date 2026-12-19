extends Control
## North-up survey. Clip actual footprints to the compass, including at the rim.
const CENTER := Vector2(80, 74)
const RADIUS := 66.0
const GOLD := Color("e8be77")
const INK := Color("0d2029")
const SCALE := 0.83
var player: CharacterBody3D
var status: Label
var footprints: Array
var previous := Vector2i.MAX
var heading := -1.0
var disc := PackedVector2Array()

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	size = Vector2(160, 172)
	position = Vector2(get_parent_control().size.x - 180, 6)
	for i in 96:
		disc.append(CENTER + Vector2.RIGHT.rotated(i * TAU / 96) * RADIUS)
	status.position = Vector2(32, 112)
	status.add_theme_constant_override("outline_size", 5)
	status.add_theme_color_override("font_outline_color", INK)
	_process(0)

func _process(_delta):
	var local := Vector2i(floori(player.position.x), ceili(player.position.z))
	var angle: float = snappedf(player.camera_yaw, 0.02)
	if previous == local and heading == angle:
		return
	previous = local
	heading = angle
	var city := WorldConfig.SAFE_CITY_FOOTPRINT_M / 2
	if absf(player.position.x) < city.x and absf(player.position.z) < city.y:
		status.text = "Foundry City  •  Safe settlement"
	elif player.position.x < -SectorIndex.CHUNK_SIZE_M / 2:
		status.text = "Old Mill  •  Farmland" if abs(local.x + 500) < 30 and abs(local.y) < 50 else "Western Farmland"
	else:
		status.text = "Foundry outskirts"
	queue_redraw()

func _plot(rect: Rect2, color: Color):
	if not rect.intersects(Rect2(Vector2.ZERO, size)):
		return
	var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for polygon in Geometry2D.intersect_polygons(disc, corners):
		draw_colored_polygon(polygon, color)

func _draw():
	var point := Vector2(previous)
	var coord := WorldConfig.WORLD_SIZE_M / 2 + point * Vector2(1, -1)
	var index := (coord / SectorIndex.CHUNK_SIZE_M).floor()
	var origin := CENTER - point * SCALE
	draw_circle(CENTER, RADIUS + 5, INK, true, -1, true)
	draw_circle(CENTER, RADIUS, Color("30493c"))
	var city := WorldConfig.SAFE_CITY_FOOTPRINT_M * SCALE
	_plot(Rect2(origin - city / 2, city), Color("484445"))
	_plot(Rect2(origin + Vector2(-750, -5) * SCALE, Vector2(1000, 10) * SCALE), Color("b49160"))
	_plot(Rect2(origin + Vector2(-5, -250) * SCALE, Vector2(10, 500) * SCALE), Color("b49160"))
	for footprint in footprints:
		_plot(Rect2(origin + footprint.position * SCALE, footprint.size * SCALE), Color("cabda4"))
	draw_arc(CENTER, RADIUS + 2, 0, TAU, 96, GOLD, 2, true)
	for i in 24:
		var direction := Vector2.UP.rotated(i * TAU / 24)
		draw_line(CENTER + direction * RADIUS, CENTER + direction * (RADIUS - (7 if i % 6 == 0 else 3)), GOLD, 1.5, true)
	draw_circle(Vector2(80, 13), 11, INK, true, -1, true)
	draw_string(ThemeDB.fallback_font, Vector2(74, 18), "N", HORIZONTAL_ALIGNMENT_CENTER, 12, 14, GOLD)
	draw_circle(CENTER, 10, INK, true, -1, true)
	var arrow := PackedVector2Array()
	for vertex in [Vector2(0,-8), Vector2(6,6), Vector2(0,3), Vector2(-6,6)]:
		arrow.append(CENTER + vertex.rotated(-heading))
	draw_colored_polygon(arrow, Color("4afbe5"))
	var caption := "%d·%d   X %d  Z %d" % [index.x, index.y, coord.x, coord.y]
	draw_rect(Rect2(13, 148, 134, 21), INK)
	draw_string(ThemeDB.fallback_font, Vector2(13, 163), caption, HORIZONTAL_ALIGNMENT_CENTER, 134, 13, GOLD)
