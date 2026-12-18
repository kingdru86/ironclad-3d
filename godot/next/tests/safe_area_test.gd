extends SceneTree
## Page margins on phones with a camera cut-out, rounded corners or gesture bar, and on computers.

const Shell = preload("res://modules/community-dashboard/shell.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	var screen := Vector2i(1080, 2340)
	check(Shell.safe_margins(Rect2i(0, 0, 1080, 2340), screen, 12) == {"left": 12, "top": 12, "right": 12, "bottom": 12}, "a full-screen safe area adds nothing")
	var notched := Shell.safe_margins(Rect2i(0, 90, 1080, 2150), screen, 12)
	check(notched["top"] == 102 and notched["bottom"] == 112 and notched["left"] == 12, "a cut-out and a gesture bar add to the top and bottom")
	var landscape := Shell.safe_margins(Rect2i(90, 0, 2160, 1080), Vector2i(2340, 1080), 12)
	check(landscape["left"] == 102 and landscape["right"] == 102, "a landscape cut-out adds to the sides")
	check(Shell.safe_margins(Rect2i(0, 900, 1080, 100), screen, 12)["top"] == 12 + screen.y / 4, "a wrong report is capped at a quarter of the screen")
	check(Shell.safe_margins(Rect2i(), Vector2i(), 12) == {"left": 12, "top": 12, "right": 12, "bottom": 12}, "no report keeps the usual margin")
	print("Safe area: %d failures" % failures)
	quit(1 if failures > 0 else 0)
