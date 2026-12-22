extends SceneTree

## The City panel (economy) and its Recovery tab (economy-recovery): MENU > CITY opens it, it joins
## the "economy" channel once per connection, shows the treasury, and the Recovery tab lists your
## lost items and the market and asks to buy. Switching either module off removes its part.

const App := preload("res://scripts/bootstrap.gd")
const ItemsClientTest := preload("res://tests/items_client_test.gd")
const Recovery := preload("res://modules/economy/recovery/provider.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func menu_entries(app) -> Array:
	return app.ui.find_children("Menu_*", "Button", true, false).map(func(b): return b.text)


func buttons(root: Node, pattern: String) -> Array:
	return root.find_children(pattern, "Button", true, false).filter(func(b): return not b.is_queued_for_deletion())


func texts(root: Node) -> String:
	return " | ".join(root.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()).map(func(l): return l.text))


func _init() -> void:
	check(Recovery.time_left(30) == "under a minute" and Recovery.time_left(3 * 3600 + 5 * 60) == "3h 5m" and Recovery.time_left(2 * 86400 + 7200) == "2d 2h", "times left read plainly")
	await process_frame
	var app = App.new()
	root.add_child(app)
	for i in 4:
		await process_frame
	for id in ["economy", "economy-recovery"]:
		check(app.module_manager.get_state(id) == "enabled", "%s is enabled" % id)
	var city = app.module_manager.modules["economy"]["provider"]
	var world = ItemsClientTest.FakeWorld.new()
	city.world_override = world
	app.selected_class = "Warrior"
	app.show_game()
	await process_frame
	city.app_tick(0.0, app)
	check(world.sent.size() == 1 and world.sent[0]["op"] == "join", "it joins the economy channel once")
	city.app_tick(0.0, app)
	check(world.sent.size() == 1, "and not again on the same connection")
	# MENU > CITY.
	app.game_screens.toggle_menu_panel(app.game_screens.game_hud)
	check("CITY" in menu_entries(app), "MENU has a CITY entry: %s" % str(menu_entries(app)))
	buttons(app.ui, "Menu_economy")[0].pressed.emit()
	await process_frame
	check(is_instance_valid(city.panel) and not is_instance_valid(app.game_screens.menu_panel), "CITY closes the menu and opens the City panel")
	check(world.sent.back() == {"op": "treasury"}, "opening asks for the treasury")
	world.handler.call({"op": "treasury", "balance": 1250, "recent": [{"at": int(Time.get_unix_time_from_system()) - 120, "amount": 300, "source": "buyback", "note": "Azure Helm"}]})
	app.event_bus.publish("items.bag", {"gold": 80, "capacity": 30, "slots": []})
	check("City treasury: 1250 gold" in texts(city.panel) and "Your gold: 80" in texts(city.panel), "the header shows the treasury and your gold")
	check("+300   buyback   Azure Helm   2m ago" in texts(city.panel), "the treasury tab lists what came in")
	var tabs: Array = buttons(city.panel, "Tab_*").map(func(b): return b.text)
	check(tabs == ["TREASURY", "RECOVERY"], "tabs: treasury and the recovery part's: %s" % str(tabs))
	# The Recovery tab.
	buttons(city.panel, "Tab_recovery")[0].pressed.emit()
	await process_frame
	check(world.sent.back() == {"op": "recovery"}, "the Recovery tab asks for the shelf")
	world.handler.call({"op": "recovery",
		"mine": [{"id": 4, "price": 72, "seconds_left": 80000, "item": {"name": "Emerald Helm", "color": "#a3eb91", "qty": 1}}],
		"market": [{"id": 9, "price": 432, "seconds_left": 600000, "owner": "Ember", "item": {"name": "Astral Greataxe", "color": "#da7cff", "qty": 1}},
			{"id": 11, "price": 15, "seconds_left": 30, "owner": "Rook", "item": {"name": "Heal Potion", "qty": 3}}]})
	await process_frame
	var shown := texts(city.panel)
	check("Emerald Helm" in shown and "72 gold" in shown and "22h 13m left" in shown, "your lost helm with its price and time: %s" % shown)
	check("Astral Greataxe" in shown and "lost by Ember" in shown and "Heal Potion  x3" in shown, "the market lists others' items, who lost them and stacks")
	check(buttons(city.panel, "Buy_4")[0].text == "BUY BACK" and buttons(city.panel, "Buy_9")[0].text == "BUY", "your items say BUY BACK, the market says BUY")
	buttons(city.panel, "Buy_9")[0].pressed.emit()
	check(world.sent.back() == {"op": "recovery_buy", "id": 9}, "BUY asks the server to buy that listing")
	world.handler.call({"op": "denied", "reason": "gold"})
	check("You do not have enough gold." in texts(city.panel), "a refusal is explained")
	world.handler.call({"op": "recovery_bought", "name": "Emerald Helm", "price": 72})
	world.handler.call({"op": "recovery", "mine": [], "market": []})
	await process_frame
	shown = texts(city.panel)
	check("Bought Emerald Helm for 72 gold." in shown and "Nothing of yours is waiting." in shown and "The market is empty." in shown, "a purchase is confirmed and the empty shelf says so")
	for bad: Variant in [{"op": "recovery", "mine": "x", "market": null}, {"op": "recovery", "mine": [5, null, {"item": "x"}]}, {"op": "treasury", "balance": "lots", "recent": "none"}]:
		world.handler.call(bad)
	check(is_instance_valid(city.panel) and city.balance == 0, "malformed messages break nothing")
	# Switching parts off.
	check(app.module_manager.disable("economy-recovery"), "the recovery part switches off")
	city.close_panel()
	city.open_panel()
	await process_frame
	check(buttons(city.panel, "Tab_*").map(func(b): return b.text) == ["TREASURY"], "without it, the City panel has only the treasury")
	city.close_panel()
	check(app.module_manager.disable("economy"), "the economy switches off")
	app.game_screens.close_menu_panel()
	app.game_screens.toggle_menu_panel(app.game_screens.game_hud)
	await process_frame
	check(not "CITY" in menu_entries(app), "without it, MENU has no CITY entry")
	app.game_screens.close_menu_panel()
	check(app.module_manager.enable("economy") and app.module_manager.enable("economy-recovery"), "both switch back on")
	app.game_screens.toggle_menu_panel(app.game_screens.game_hud)
	await process_frame
	check("CITY" in menu_entries(app), "and CITY is back")
	quit(1 if failures > 0 else 0)
