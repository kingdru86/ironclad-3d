extends SceneTree

## The items client: it joins the "items" channel once per connection, keeps the bag the server
## sends, publishes it, forwards use/discard, and turns refusals into notices.

const Items := preload("res://modules/items/provider.gd")
const ScreenIds := preload("res://scripts/screens/screen_ids.gd")

var failures := 0


class Bus:
	extends RefCounted
	signal published(topic, payload)
	var seen: Array = []

	func publish(topic: String, payload: Dictionary) -> void:
		seen.append([topic, payload])
		published.emit(topic, payload)


class Manager:
	extends RefCounted
	var event_bus := Bus.new()


class FakeWorld:
	extends RefCounted
	var online := true
	var session := 1
	var sent: Array = []
	var handler: Callable

	func listen(_channel: String, callable: Callable) -> void:
		handler = callable

	func unlisten(_channel: String) -> void:
		handler = Callable()

	func is_online() -> bool:
		return online

	func send(_channel: String, message: Dictionary, _reliable := true) -> bool:
		sent.append(message)
		return true


class FakeApp:
	extends RefCounted
	var screen = ScreenIds.Screen.GAME
	var module_manager = null
	var world_root: Node3D
	var ui: CanvasLayer
	var player: Node3D


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func _init() -> void:
	await process_frame
	var manager := Manager.new()
	var world := FakeWorld.new()
	var app := FakeApp.new()
	app.world_root = Node3D.new()
	app.ui = CanvasLayer.new()
	app.player = Node3D.new()
	root.add_child(app.world_root)
	root.add_child(app.ui)
	app.world_root.add_child(app.player)
	var items := Items.new()
	items.world_override = world
	check(items.module_enable(manager), "enables")
	items.app_tick(0.1, app)
	check(world.sent == [{"op": "join"}], "joins once the world is online")
	items.app_tick(0.1, app)
	check(world.sent.size() == 1, "does not join twice in one session")
	world.handler.call({"op": "bag", "gold": 120, "capacity": 30, "slots": [{"slot": 0, "id": "heal_potion", "name": "Heal Potion", "qty": 3}]})
	check(items.gold == 120 and items.capacity == 30 and items.slots.size() == 1, "keeps the bag the server sent")
	check(manager.event_bus.seen.back()[0] == "items.bag" and manager.event_bus.seen.back()[1]["gold"] == 120, "publishes items.bag")
	world.handler.call({"op": "bag", "gold": 1, "capacity": 30, "slots": "junk"})
	check(items.slots.is_empty(), "junk slots read as empty")
	manager.event_bus.publish("items.use", {"slot": 2})
	manager.event_bus.publish("items.discard", {"slot": 1, "qty": 4})
	manager.event_bus.publish("items.request", {})
	check(world.sent.slice(1) == [{"op": "use", "slot": 2}, {"op": "discard", "slot": 1, "qty": 4}, {"op": "bag"}], "forwards use, discard and request")
	world.handler.call({"op": "denied", "reason": "use"})
	check(manager.event_bus.seen.back() == ["items.notice", {"text": "That cannot be used"}], "a refusal becomes a readable notice")
	world.handler.call({"op": "denied", "reason": "zzz"})
	check(manager.event_bus.seen.back()[1]["text"] == "Refused", "an unknown reason still gets a notice")
	# Loot on the ground: beams appear, PICK UP shows within reach for drops you may take.
	world.handler.call({"op": "drops", "list": [
		{"id": 5, "p": [1.0, 0.0, 1.0], "name": "Azure Visor", "color": "#66b6ff", "rarity": "rare", "yours": true},
		{"id": 6, "p": [2.0, 0.0, 0.0], "name": "Iron Greaves", "color": "#f0f0f0", "rarity": "common", "yours": false},
		{"id": 7, "p": "broken"}]})
	check(items.ground.size() == 2 and app.world_root.get_node_or_null("LootDrop5") != null, "each drop shows as a beam on the ground; broken entries are skipped")
	var name_label: Label3D = app.world_root.get_node("LootDrop5").get_children().filter(func(c): return c is Label3D)[0]
	check(name_label.text == "Azure Visor" and name_label.modulate.is_equal_approx(Color("#66b6ff")), "the beam is named and coloured by rarity")
	check(manager.event_bus.seen.any(func(e): return e[0] == "items.drops"), "publishes items.drops")
	app.player.position = Vector3(1.5, 0, 1.5)
	items.app_tick(0.1, app)
	check(items.pickup_button != null and items.pickup_button.visible and items.pickup_button.text.ends_with("Azure Visor"), "PICK UP shows for the nearest drop you may take")
	items.pick_up_nearest()
	check(world.sent.back() == {"op": "pickup", "drop": 5}, "PICK UP asks for that drop")
	app.player.position = Vector3(2.0, 0, 0.2)
	items.app_tick(0.1, app)
	check(items.pickup_button.text.ends_with("Azure Visor"), "someone else's drop is never offered, even when it is nearer")
	app.player.position = Vector3(40, 0, 40)
	items.app_tick(0.1, app)
	check(not items.pickup_button.visible, "out of reach, PICK UP hides")
	world.handler.call({"op": "picked", "name": "Azure Visor"})
	check(manager.event_bus.seen.back() == ["items.notice", {"text": "Picked up Azure Visor"}], "a pickup is announced")
	world.handler.call({"op": "drops", "list": []})
	await process_frame
	check(items.ground.is_empty() and app.world_root.get_node_or_null("LootDrop5") == null, "taken drops vanish")
	world.handler.call({"op": "denied", "reason": "not_yours"})
	check(manager.event_bus.seen.back()[1]["text"].contains("first pick"), "the owner's minute is explained")
	# Equipment: what is worn is kept and published; equip and take off go to the server.
	world.handler.call({"op": "worn", "slots": {"head": {"name": "Azure Visor", "color": "#66b6ff"}}, "bp": 3})
	check(items.worn.has("head") and items.worn_bp == 3 and manager.event_bus.seen[-3][0] == "items.worn" and manager.event_bus.seen.back() == ["actor.hold", {"key": "local", "hand": "left", "model": "", "grip": ""}], "keeps and publishes what is worn (nothing in the left hand without an off-hand)")
	manager.event_bus.publish("items.equip", {"slot": 4})
	manager.event_bus.publish("items.equip", {"slot": 5, "hand": "off"})
	manager.event_bus.publish("items.unequip", {"worn": "head"})
	check(world.sent.slice(-3) == [{"op": "equip", "slot": 4}, {"op": "equip", "slot": 5, "hand": "off"}, {"op": "unequip", "worn": "head"}], "forwards equip, equip to the off-hand, and take off")
	manager.event_bus.publish("items.request", {})
	check(manager.event_bus.seen.back()[0] == "items.worn" and manager.event_bus.seen.back()[1]["bp"] == 3, "a screen that asks gets what is worn right away")
	# The worn weapon's model goes to the character's hand.
	world.handler.call({"op": "worn", "slots": {"weapon": {"type": "gear", "gear_slot": "weapon", "kind": "sword"}}, "bp": 5})
	check(manager.event_bus.seen[-2] == ["actor.hold", {"key": "local", "model": "res://modules/items/models/sword.glb", "grip": ""}], "a worn sword is put in the hand")
	world.handler.call({"op": "worn", "slots": {"weapon": {"type": "gear", "gear_slot": "weapon", "kind": "crossbow"}}, "bp": 5})
	check(manager.event_bus.seen.back()[1]["model"] == "", "a bow has no model yet, so the built-in blade stays")
	world.handler.call({"op": "worn", "slots": {}, "bp": 0})
	check(manager.event_bus.seen.back()[1]["model"] == "", "taking the weapon off gives the built-in blade back")
	world.handler.call({"op": "worn", "slots": {"head": {"name": "Azure Visor", "color": "#66b6ff"}}, "bp": 3})
	world.handler.call({"op": "denied", "reason": "class"})
	check(manager.event_bus.seen.back()[1]["text"] == "Your class cannot wear that", "a class lock is explained")
	# Icons: gear views get the art for their slot, a weapon by its kind.
	var Items2 = preload("res://modules/items/provider.gd")
	check(Items2.icon_for({"type": "gear", "gear_slot": "head"}).ends_with("helmet.png"), "a helm shows the helmet icon")
	check(Items2.icon_for({"type": "gear", "gear_slot": "weapon", "kind": "crossbow"}).ends_with("/crossbow.png") and Items2.icon_for({"type": "gear", "gear_slot": "weapon", "kind": "greataxe"}).ends_with("/greataxe.png") and Items2.icon_for({"type": "gear", "gear_slot": "weapon", "kind": "spear"}).ends_with("/sword.png"), "each weapon kind shows its own icon; a kind without one borrows the sword")
	check(Items2.icon_for({"type": "gear", "gear_slot": "offhand", "kind": "shield"}).ends_with("/shield.png") and Items2.icon_for({"type": "gear", "gear_slot": "offhand", "kind": "lantern"}) == "", "off-hands show their own icon; an unknown one shows text")
	check(Items2.icon_for({"type": "gear", "gear_slot": "legs"}).ends_with("/legs.png") and Items2.icon_for({"type": "gear", "gear_slot": "shoulders"}).ends_with("/shoulders.png") and Items2.icon_for({"id": "heal_potion"}) == "", "every armour slot has its icon; potions show text")
	check(Items2.slot_marker("chassis").ends_with("slots/chest.png") and Items2.slot_marker("module").ends_with("slots/amulet.png") and Items2.slot_marker("weapon").ends_with("slots/weapon.png") and Items2.slot_marker("") == "", "empty slots have faint markers")
	check(Items2.icon_for({"type": "gear", "gear_slot": "weapon", "kind": "sword"}).ends_with("sword.png") and Items2.icon_for({"type": "gear", "gear_slot": "weapon", "kind": "bow"}).ends_with("bow.png"), "a kind with its own art uses it")
	check(Items2.held_model({"weapon": {"kind": "bow"}}).ends_with("bow.glb") and Items2.held_model({"offhand": {"kind": "shield"}}, "offhand").ends_with("shield.glb") and Items2.held_model({"weapon": {"kind": "spear"}}).ends_with("sword.glb"), "each kind holds its own model; a melee kind without one holds the sword")
	check(Items2.grip_of({"weapon": {"kind": "bow"}}) == "stand" and Items2.grip_of({"weapon": {"kind": "staff"}}) == "two_hand" and Items2.grip_of({"weapon": {"kind": "glaive"}}) == "two_hand" and Items2.grip_of({"weapon": {"kind": "axe"}}) == "" and Items2.grip_of({"offhand": {"kind": "quiver"}}, "offhand") == "upright", "bows are carried upright in the hand, staves and glaives in both hands; quivers hang upright; axes point ahead")
	check(Items2.grip_of({"offhand": {"kind": "orb"}}, "offhand") == "float" and Items2.grip_of({"offhand": {"kind": "tome"}}, "offhand") == "float_read" and Items2.grip_of({"offhand": {"kind": "shield"}}, "offhand") == "", "orbs float above the palm, tomes float open, shields are held")
	world.handler.call({"op": "bag", "gold": 0, "capacity": 30, "slots": [{"slot": 0, "type": "gear", "gear_slot": "drive", "name": "Iron Striders"}]})
	check(str(items.slots[0].get("icon", "")).ends_with("boots.png"), "bag views carry the icon path")
	# Remains: markers on the ground, LOOT within reach, the panel, TAKE and TAKE ALL.
	world.handler.call({"op": "remains_near", "list": [{"id": 3, "p": [0.0, 0.0, 0.0], "owner": "Hero1", "count": 2, "yours": false}]})
	check(app.world_root.get_node_or_null("Remains3") != null and app.world_root.get_node("Remains3/Name").text == "Hero1's remains (2)", "remains show on the ground with their owner and item count")
	app.player.position = Vector3(1, 0, 1)
	items.app_tick(0.1, app)
	check(items.loot_button != null and items.loot_button.visible and items.loot_button.text.contains("Hero1"), "LOOT shows within reach")
	items.open_nearest_remains()
	check(world.sent.back() == {"op": "open_remains", "remains": 3}, "LOOT opens the nearest remains")
	world.handler.call({"op": "remains", "id": 3, "owner": "Hero1", "yours": false, "seconds_left": 2650, "items": [
		{"slot": 0, "type": "gear", "gear_slot": "head", "name": "Azure Visor", "color": "#66b6ff"},
		{"slot": 1, "id": "heal_potion", "name": "Heal Potion", "qty": 7}]})
	check(items.loot_panel != null and items.open_remains == 3 and not items.loot_button.visible, "the loot panel opens and LOOT hides")
	var texts: Array = items.loot_panel.find_children("*", "Label", true, false).map(func(l): return l.text)
	check(texts.has("Hero1's remains  •  45 min left") and texts.has("Heal Potion  x7"), "it lists the items and the time left")
	var takes: Array = items.loot_panel.find_children("*", "Button", true, false).filter(func(b): return b.text == "TAKE")
	takes[1].pressed.emit()
	check(world.sent.back() == {"op": "take_remains", "remains": 3, "index": 1}, "TAKE asks for that item")
	items.loot_panel.find_children("*", "Button", true, false).filter(func(b): return b.text == "TAKE ALL")[0].pressed.emit()
	check(world.sent.back() == {"op": "take_remains", "remains": 3, "index": -1}, "TAKE ALL asks for everything")
	app.player.position = Vector3(30, 0, 30)
	items.app_tick(0.1, app)
	check(items.loot_panel == null and items.open_remains == -1, "walking away closes the panel")
	world.handler.call({"op": "remains_near", "list": []})
	await process_frame
	check(app.world_root.get_node_or_null("Remains3") == null, "emptied remains vanish")
	world.handler.call({"op": "lost_items", "count": 3, "minutes": 45})
	check(items._toast != null and items._toast.text == "You died. 3 items lie where you fell for 45 minutes.", "dying tells you where your items are")
	world.session = 2
	items.app_tick(0.1, app)
	check(world.sent.back() == {"op": "join"} and items.gold == 0 and items.worn.is_empty(), "a new connection clears the bag and what is worn, and joins again")
	world.online = false
	var before := world.sent.size()
	manager.event_bus.publish("items.use", {"slot": 0})
	check(world.sent.size() == before, "nothing is sent while offline")
	items.module_disable(manager)
	check(not world.handler.is_valid(), "disabling stops listening")
	print("items client test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
