extends SceneTree

## The game versions client: joins the "versions" channel once per connection, shows the round of a
## Seasonal or Blitz character under the place name and says it once in the chat; Eternal shows
## nothing; switched off, the line is gone.

const App := preload("res://scripts/bootstrap.gd")
const ItemsClientTest := preload("res://tests/items_client_test.gd")
const Versions := preload("res://modules/versions/provider.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func round_label(app) -> Label:
	var found: Array = app.ui.find_children("RoundLabel", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion())
	return found[0] if not found.is_empty() else null


func _init() -> void:
	check(Versions.time_left(14 * 86400) == "14d left" and Versions.time_left(5 * 3600 + 10) == "5h left" and Versions.time_left(30) == "1m left" and Versions.time_left(0) == "ending", "times left read plainly")
	check(Versions.describe({"label": "Round", "number": 2, "seconds_left": 13 * 86400, "xp_rate": 3.0, "drop_rate": 2.0}, 0) == "ROUND 2  •  13d left  •  XP x3  •  DROPS x2", "Blitz shows its round and rates")
	check(Versions.describe({"label": "Season", "number": 1, "seconds_left": 89 * 86400, "xp_rate": 1.0, "drop_rate": 1.0}, 0) == "SEASON 1  •  89d left", "normal rates are not shown")
	check(Versions.describe({"version": "Eternal"}, 0).is_empty() and Versions.describe({"number": "x", "seconds_left": null}, 0).is_empty(), "Eternal and malformed rounds show nothing")
	await process_frame
	var app = App.new()
	root.add_child(app)
	for i in 4:
		await process_frame
	check(app.module_manager.get_state("versions") == "enabled", "versions is enabled")
	var versions = app.module_manager.modules["versions"]["provider"]
	var world = ItemsClientTest.FakeWorld.new()
	versions.world_override = world
	var lines: Array = []
	app.event_bus.published.connect(func(topic, payload): if topic == "chat.line" and "You play" in str(payload.get("text")): lines.append(payload["text"]))
	app.selected_class = "Warrior"
	app.show_game()
	await process_frame
	versions.app_tick(0.0, app)
	versions.app_tick(0.0, app)
	check(world.sent == [{"op": "join"}], "it joins the versions channel once per connection")
	world.handler.call({"op": "round", "version": "Eternal"})
	versions.app_tick(0.0, app)
	check(round_label(app) == null and lines.is_empty(), "Eternal shows nothing")
	world.handler.call({"op": "round", "version": "Blitz", "label": "Round", "number": 1, "seconds_left": 14 * 86400, "xp_rate": 3.0, "drop_rate": 2.0})
	versions.app_tick(0.0, app)
	check(round_label(app) != null and round_label(app).text == "ROUND 1  •  14d left  •  XP x3  •  DROPS x2", "Blitz shows its round in the HUD")
	check(lines.size() == 1 and "Blitz: ROUND 1" in lines[0] and "moves to Eternal" in lines[0], "and says it once in the chat: %s" % str(lines))
	world.handler.call({"op": "round", "version": "Blitz", "label": "Round", "number": 1, "seconds_left": 14 * 86400 - 60})
	check(lines.size() == 1, "not again on the same connection")
	check(app.module_manager.disable("versions"), "versions switches off")
	await process_frame
	check(round_label(app) == null, "without it the round line is gone")
	quit(1 if failures > 0 else 0)
