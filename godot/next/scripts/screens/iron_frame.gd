extends StyleBox
## The game's window frame, drawn in code so every window shares one look without artwork:
## a dark iron fill, a black outer line, a thick iron edge, a thin gold trim set inside it, and
## gold corner brackets with rivets. Used by game_style.window(); a "panel_frame" picture from
## hud-frames replaces it when one is installed.

@export var fill := Color("#121316f2")
@export var edge := Color("#5b5345")
@export var gold := Color("#c9a35a")
@export var outline := Color("#050506")
## Width of the iron edge, and how far the gold trim sits inside the outer line.
@export var edge_width := 3.0
@export var trim_inset := 7.0
## Length and thickness of the corner brackets.
@export var corner := 16.0
@export var corner_width := 3.0


func _init() -> void:
	set_content_margin_all(18)


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var rs := RenderingServer
	# A soft shadow under the window.
	for step in 3:
		var spread := 4.0 + step * 4.0
		rs.canvas_item_add_rect(to_canvas_item, rect.grow(spread), Color(0, 0, 0, 0.12))
	rs.canvas_item_add_rect(to_canvas_item, rect, fill)
	_border(to_canvas_item, rect, 1.0, outline)
	_border(to_canvas_item, rect.grow(-1.0), edge_width, edge)
	_border(to_canvas_item, rect.grow(-1.0 - edge_width), 1.0, outline)
	var inset := rect.grow(-trim_inset)
	if inset.size.x > 4.0 and inset.size.y > 4.0:
		_border(to_canvas_item, inset, 1.0, Color(gold, 0.45))
	var length := minf(corner, minf(rect.size.x, rect.size.y) * 0.25)
	for flip in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var origin := Vector2(rect.position.x if flip.x > 0 else rect.end.x, rect.position.y if flip.y > 0 else rect.end.y)
		origin += Vector2(flip.x, flip.y) * 1.0
		# The bracket: one bar along the top or bottom edge, one along the side.
		rs.canvas_item_add_rect(to_canvas_item, _box(origin, Vector2(length * flip.x, corner_width * flip.y)), gold)
		rs.canvas_item_add_rect(to_canvas_item, _box(origin, Vector2(corner_width * flip.x, length * flip.y)), gold)
		# A rivet just inside the bracket.
		var rivet := origin + Vector2(flip.x, flip.y) * (corner_width + 3.0)
		rs.canvas_item_add_rect(to_canvas_item, _box(rivet, Vector2(3.0 * flip.x, 3.0 * flip.y)), Color(gold, 0.85))


## A rectangle `width` thick around the inside of `rect`.
func _border(to_canvas_item: RID, rect: Rect2, width: float, color: Color) -> void:
	var rs := RenderingServer
	rs.canvas_item_add_rect(to_canvas_item, Rect2(rect.position, Vector2(rect.size.x, width)), color)
	rs.canvas_item_add_rect(to_canvas_item, Rect2(Vector2(rect.position.x, rect.end.y - width), Vector2(rect.size.x, width)), color)
	rs.canvas_item_add_rect(to_canvas_item, Rect2(rect.position, Vector2(width, rect.size.y)), color)
	rs.canvas_item_add_rect(to_canvas_item, Rect2(Vector2(rect.end.x - width, rect.position.y), Vector2(width, rect.size.y)), color)


## A rectangle from `origin` spanning `size`, where a negative size grows left or up.
static func _box(origin: Vector2, size: Vector2) -> Rect2:
	return Rect2(origin, size).abs()
