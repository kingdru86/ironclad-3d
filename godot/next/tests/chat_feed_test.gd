extends SceneTree

## The chat feed: nearly invisible at rest, bright for a new line, fading back, last six lines.

const Model := preload("res://modules/chat-feed/feed_model.gd")
const Feed := preload("res://modules/chat-feed/provider.gd")
const ScreenIds := preload("res://scripts/screens/screen_ids.gd")

var failures := 0


class FakeApp:
	var screen = ScreenIds.Screen.GAME
	var ui := CanvasLayer.new()


class FakeManager:
	var event_bus


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func _init() -> void:
	check(Model.alpha_for(0.0) == 1.0 and Model.alpha_for(Model.HOLD) == 1.0, "a new line is fully visible and holds")
	check(is_equal_approx(Model.alpha_for(Model.HOLD + Model.FADE * 0.5), (1.0 + Model.IDLE_ALPHA) / 2.0), "it fades halfway after half the fade time")
	check(Model.alpha_for(60.0) == Model.IDLE_ALPHA and Model.IDLE_ALPHA < 0.2, "at rest it is almost invisible")
	var many: Array = []
	for index in 10:
		many.append(index)
	check(Model.trimmed(many) == [4, 5, 6, 7, 8, 9], "only the last six lines are kept")
	check(Model.color_for("World") != Model.color_for("nothing"), "known channels have their own colour")
	check(Model.spot(Vector2(1519, 701)).y + Model.HEIGHT <= 701 - 80, "the feed sits above the action bar")

	var app := FakeApp.new()
	root.add_child(app.ui)
	var bus := IroncladEventBus.new()
	var manager := FakeManager.new()
	manager.event_bus = bus
	var feed := Feed.new()
	feed.module_enable(manager)
	bus.publish("chat.line", {"channel": "World", "text": "hello"})
	check(feed.lines.size() == 1, "a chat.line event adds a line, even before the game screen exists")
	feed.app_tick(0.0, app)
	await process_frame
	check(app.ui.get_child_count() == 1 and feed._box.get_child_count() == 1, "the feed is built on the game screen with its line")
	feed.add_line("System", "old one", Time.get_ticks_msec() - 60000)
	feed.app_tick(0.0, app)
	check(is_equal_approx(feed._root.modulate.a, Model.IDLE_ALPHA), "an old line leaves the feed almost invisible")
	feed.add_line("Party", "new one")
	feed.app_tick(0.0, app)
	check(feed._root.modulate.a == 1.0, "a new line lights it up again")
	for index in 9:
		feed.add_line("World", "line %d" % index)
	check(feed.lines.size() == 6, "the log never grows past six lines")
	app.screen = ScreenIds.Screen.TITLE
	feed.app_tick(0.0, app)
	check(feed._root == null and feed.lines.size() == 6, "leaving the game removes the nodes but keeps the lines")
	quit(1 if failures > 0 else 0)
