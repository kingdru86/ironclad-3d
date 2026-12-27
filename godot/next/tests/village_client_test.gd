extends SceneTree

## The village (client): it joins once per connection, stands the townsfolk where the server says
## and asks for their looks, shows TALK near someone, builds the panel from the server's reply
## (services, stock, offers, vault) with buttons that only ask, closes when you walk away, and
## switched off leaves nothing behind.

const App := preload("res://scripts/bootstrap.gd")
const ItemsClientTest := preload("res://tests/items_client_test.gd")
const Village := preload("res://modules/village/provider.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func buttons(root: Node, pattern: String) -> Array:
	return root.find_children(pattern, "Button", true, false).filter(func(b): return not b.is_queued_for_deletion())


func _init() -> void:
	check(is_equal_approx(Village.flat_gap(Vector3(0, 5, 0), Vector3(3, 0, 4)), 5.0), "distance ignores height")
	await process_frame
	var app = App.new()
	root.add_child(app)
	for i in 4:
		await process_frame
	check(app.module_manager.get_state("village") == "enabled", "village is enabled")
	var village = app.module_manager.modules["village"]["provider"]
	var world = ItemsClientTest.FakeWorld.new()
	village.world_override = world
	var dressed: Array = []
	app.module_manager.event_bus.published.connect(func(topic, payload): if topic == "appearance.dress": dressed.append(payload))
	app.selected_class = "Warrior"
	app.show_game()
	await process_frame
	village.app_tick(0.0, app)
	village.app_tick(0.0, app)
	check(world.sent.size() == 1 and world.sent[0] == {"op": "join"}, "it joins the village channel once")
	var look := {"body": "female", "gear": {"chassis": [0, 1]}}
	world.handler.call({"op": "npcs", "list": [
		{"id": "innkeeper", "name": "Marta the Innkeeper", "role": "Innkeeper", "at": [-24.0, -3.0], "facing": 0.0, "look": look},
		{"id": "elder", "name": "Elder Wenna", "role": "Elder", "at": [14.0, -26.6], "facing": 180.0, "look": {}},
		{"id": "broken", "at": "nowhere"}]})
	check(village.people.size() == 2 and village.people["innkeeper"].position == Vector3(-24, 0, -3), "townsfolk stand where the server says; bad rows are skipped")
	check(dressed.size() == 2 and dressed[0] == {"key": "npc_innkeeper", "look": look}, "each is dressed through appearance.dress")
	var anchors: Array = app.get_tree().get_nodes_in_group("actor_visuals").filter(func(n): return str(n.get_meta("actor_key", "")) == "npc_innkeeper")
	check(anchors.size() == 1, "and stands in the shared actor_visuals group")
	# Far away: no TALK. Close up: TALK names them, and it asks the server.
	app.player.global_position = Vector3(0, 0, 0)
	village.app_tick(0.0, app)
	check(not (is_instance_valid(village.talk_button) and village.talk_button.visible), "no TALK button far from everyone")
	app.player.global_position = Vector3(-24, 0, -1)
	village.app_tick(0.0, app)
	check(is_instance_valid(village.talk_button) and village.talk_button.visible and village.talk_button.text.contains("MARTA"), "walking up shows TALK  MARTA")
	village.talk_button.pressed.emit()
	check(world.sent.back() == {"op": "talk", "npc": "innkeeper"}, "TALK asks the server")
	world.handler.call({"op": "talk", "npc": "innkeeper", "name": "Marta the Innkeeper", "role": "Innkeeper", "line": "Welcome.",
		"services": ["rest", "storage"], "vault": [{"index": 0, "name": "Heal Potion x5"}], "bag": [{"slot": 2, "name": "Iron Ore"}]})
	await process_frame
	check(is_instance_valid(village.panel), "the reply opens the panel")
	check(buttons(village.panel, "Do_REST").size() == 1 and buttons(village.panel, "Do_TAKE").size() == 1 and buttons(village.panel, "Do_STORE").size() == 1, "rest, take and store are offered")
	check(buttons(village.panel, "Do_BUY").is_empty() and buttons(village.panel, "Do_CLEANSE").is_empty(), "and nothing she does not offer")
	village.app_tick(0.0, app)
	check(not village.talk_button.visible, "TALK hides while talking")
	buttons(village.panel, "Do_STORE")[0].pressed.emit()
	check(world.sent.back() == {"op": "store", "npc": "innkeeper", "slot": 2}, "STORE asks for that bag slot")
	buttons(village.panel, "Do_REST")[0].pressed.emit()
	check(world.sent.back() == {"op": "rest", "npc": "innkeeper"}, "REST asks to rest")
	world.handler.call({"op": "denied", "reason": "gold"})
	check((village.panel.find_child("Status", true, false) as Label).text == "You do not have enough gold.", "refusals read plainly")
	# A shop: stock and offers.
	world.handler.call({"op": "talk", "npc": "innkeeper", "name": "Marta", "role": "", "line": "Hm.", "services": ["shop", "buys"],
		"stock": [{"id": "bow_1", "name": "Hunting Bow", "price": 45, "level": 1}], "offers": [{"slot": 4, "name": "Rusty Blade", "price": 7}]})
	await process_frame
	buttons(village.panel, "Do_BUY")[0].pressed.emit()
	check(world.sent.back() == {"op": "buy", "npc": "innkeeper", "item": "bow_1"}, "BUY asks for that stock row")
	buttons(village.panel, "Do_SELL")[0].pressed.emit()
	check(world.sent.back() == {"op": "sell", "npc": "innkeeper", "slot": 4}, "SELL offers that bag slot")
	# Walking away ends the conversation.
	app.player.global_position = Vector3(0, 0, 0)
	village.app_tick(0.0, app)
	check(not is_instance_valid(village.panel), "walking away closes the panel")
	# Switched off: nobody left standing.
	var person = village.people["elder"]
	check(app.module_manager.disable("village"), "the village switches off")
	await process_frame
	check(not is_instance_valid(person) or person.is_queued_for_deletion(), "switched off, the townsfolk are gone")
	check(village.people.is_empty() and not is_instance_valid(village.talk_button), "and so is the button")
	app.queue_free()
	await process_frame
	print("village client test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
