extends SceneTree

## The combat client module inside the real app shell, with a stand-in for the
## world-network connection: it joins combat when the world welcomes the player, draws
## the monsters the server reports, targets and attacks them (only within range and on
## the class interval), shows hits and life, and handles death and respawn.

const Combat := preload("res://modules/combat/provider.gd")

var failures := 0


class FakeWorld:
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

	func my_id() -> int:
		return 7

	func position_of_other(_id: int) -> Variant:
		return null

	func send(channel: String, message: Dictionary, _reliable := true) -> bool:
		sent.append([channel, message])
		return true

	func ops(op: String) -> Array:
		return sent.filter(func(entry): return entry[1].get("op") == op)

	func deliver(message: Dictionary) -> void:
		message["ch"] = "combat"
		handler.call(message)


func _initialize() -> void:
	call_deferred("verify")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func verify() -> void:
	var app = load("res://scripts/bootstrap.gd").new()
	root.add_child(app)
	await process_frame
	app.show_game()
	await process_frame
	var world := FakeWorld.new()
	var combat := Combat.new()
	combat.world_override = world
	combat.app_tick(0.016, app)
	check(world.ops("join").size() == 1, "joins combat once the world is online")
	combat.app_tick(0.016, app)
	check(world.ops("join").size() == 1, "joins only once per world session")
	world.deliver({"op": "ready", "class": "Warrior", "life": 260, "range": 2.5, "interval": 1.2, "respawn": 5.0, "level": 2, "xp": 30, "next": 283, "safe": {"center": [-6.0, 6.0], "half_extent": 9.0}})
	check(combat.max_hp == 260, "ready sets life")
	check(combat.level == 2 and combat.xp == 30 and combat.xp_next == 283, "ready sets level and XP")
	check(is_instance_valid(combat._border) and combat._border.get_child_count() == 4 and combat._border.get_parent() == app.world_root, "the safe zone is outlined on the ground")

	# The same slot can respawn as a different species between snapshots.
	world.deliver({"op":"snap", "mobs":[{"id":4,"k":"carrion","n":"Carrion","p":[0,0,4],
		"focus":[1,0,6],"face":[0,0,1],"clip":"Pounce","serial":111,"age":620}]})
	var animal = combat.monsters[4]
	check(animal._rig.get_bone_count() == 75, "Carrion uses the articulated rig")
	check(animal._anim.current_animation == "Pounce", "snapshot starts attack in progress")
	animal._anim.advance(0.05)
	animal._process(0.05)
	check(absf(animal._rig.get_bone_pose_position(animal._rig.find_bone("Root")).z) < 0.01, "no duplicated pounce travel")
	check(animal._rig.get_bone_pose_rotation(animal._rig.find_bone("EyeL")) != Quaternion.IDENTITY, "eyes track focus")
	for action in ["Claw Swipe", "Bite"]:
		animal.sync_motion({"clip":action, "serial":animal._serial + 1}, null, null)
		check(animal._anim.current_animation == action, "plays " + action)
	animal.sync_motion({}, null, null)
	animal.set_target(Vector3(0,0,5))
	animal._process(0.1)
	check(animal._anim.current_animation == "Run", "chase uses Run")

	# Monsters from a snapshot appear in the world; missing ones disappear.
	app.player.global_position = Vector3(0, 0.1, 0)
	world.deliver({"op": "snap", "me": {"hp": 250, "max": 260, "dead": false}, "mobs": [
		{"id": 3, "k": "scrap_raider", "n": "Scrap Raider", "p": [1.5, 0.1, 0.0], "hp": 140, "max": 140},
		{"id": 4, "k": "rust_hound", "n": "Rust Hound", "p": [0.0, 0.1, 9.0], "hp": 90, "max": 90},
		{"id": "bad", "p": [0, 0, 0]}, {"id": 5, "p": ["x", 0, 0]}]})
	check(combat.monsters.size() == 2 and combat.hp == 250, "snapshot draws valid monsters and own life")
	check(combat.monsters[3].get_parent() == app.world_root, "monsters live in the world")

	# Attack picks the nearest monster, sends one request, then waits for the interval.
	combat._start_attack()
	check(combat.target_id == 3 and combat.attacking, "attacking without a target picks the nearest monster")
	combat._select(-1)
	combat.cast_skill("shock_burst")
	check(combat.target_id == 3 and world.ops("skill").size() == 1 and world.ops("skill")[0][1]["target"] == 3, "casting a skill without a target aims at the nearest monster")
	combat._on_event("combat.allocate", {"attribute": "willpower"})
	combat._on_event("combat.rebirth", {})
	check(world.ops("allocate").size() == 1 and world.ops("allocate")[0][1]["attribute"] == "willpower" and world.ops("rebirth").size() == 1, "the sheet's + and REBIRTH reach the server")
	world.deliver({"op": "skill", "id": "repair_pulse", "cooldown": 12.0, "healed": 40})
	check(combat._floaters.any(func(f): return f["label"].text == "Repair Pulse  +40"), "an accepted skill shows its name and what it healed")
	# A cast near the player is passed on for the effects to show; one out of sight is skipped.
	var bus := IroncladEventBus.new()
	var seen: Array = []
	bus.published.connect(func(topic: String, payload: Dictionary) -> void:
		if topic == "combat.cast_seen":
			seen.append(payload))
	combat._events = bus
	world.deliver({"op": "cast", "id": "shock_burst", "src": "p7", "dst": "m3", "level": 2})
	check(seen.size() == 1 and seen[0]["caster"] == app.player and seen[0]["level"] == 2 and seen[0]["from"] == app.player.global_position
		and (seen[0]["to"] as Vector3).is_equal_approx(combat.monsters[3].global_position), "the player's cast is passed on with who, where and which level")
	world.deliver({"op": "cast", "id": "heal", "src": "p9", "dst": "p9", "level": 1})
	check(seen.size() == 1, "a cast by a player out of sight is skipped")
	combat._events = null
	check(world.ops("attack").size() == 1 and world.ops("attack")[0][1]["target"] == 3, "one attack request is sent")
	combat.app_tick(0.1, app)
	check(world.ops("attack").size() == 1, "no second request before the interval")
	world.deliver({"op": "hit", "src": "p7", "dst": "m3", "amount": 25, "crit": true, "dodged": false, "hp": 115, "max": 140})
	check(combat.monsters[3].hp == 115, "a hit updates the monster's life")
	check(combat._ui.find_children("*", "Label", true, false).any(func(label): return label.text == "25!"), "a critical hit shows a floating number")
	for _frame in 15:
		combat.app_tick(0.1, app)
	check(world.ops("attack").size() == 2, "auto-attack swings again after the interval")

	# Out of range: no request, a notice instead.
	combat._cycle_target()
	check(combat.target_id == 4 and not combat.attacking, "Tab picks the next monster and stops attacking")
	combat._swing_ready_in = 0.0
	combat._start_attack()
	check(world.ops("attack").size() == 2 and combat._notice.text == "Too far away", "out-of-range attacks are not sent")

	# Refusals stop the attack where retrying cannot help.
	world.deliver({"op": "denied", "reason": "safe"})
	check(not combat.attacking and combat._notice.text.contains("city walls"), "a safe-zone refusal stops attacking and says why")
	world.deliver({"op": "warning", "text": "No fighting inside the city walls. The guards are watching."})
	check(combat._notice.text.begins_with("No fighting") and combat._notice_left > combat.NOTICE_SECONDS, "a guard's warning stays up longer")

	# Guards are never targeted; a tap or click on a monster targets it and starts the fight.
	world.deliver({"op": "snap", "me": {"hp": 250, "max": 260, "dead": false}, "mobs": [
		{"id": 3, "k": "scrap_raider", "n": "Scrap Raider", "p": [1.5, 0.1, 0.0], "hp": 140, "max": 140},
		{"id": 4, "k": "rust_hound", "n": "Rust Hound", "p": [0.0, 0.1, 9.0], "hp": 90, "max": 90},
		{"id": 9, "k": "town_guard", "n": "Town Guard", "p": [0.4, 0.1, 0.0], "hp": 9000, "max": 9000}]})
	combat._select(-1)
	combat.attacking = false
	check(combat._nearest_monster(combat.AUTO_TARGET_M, -1) == 3, "the nearest-monster pick skips the guard")
	var eye := Camera3D.new()
	app.world_root.add_child(eye)
	eye.look_at_from_position(Vector3(0, 6, -10), Vector3(0, 1, 4))
	eye.make_current()
	combat.tap_at(eye.unproject_position(combat.monsters[9].global_position + Vector3.UP))
	check(combat.target_id == -1 and combat._notice.text.contains("guards keep the peace"), "tapping a guard does not target it")
	combat.tap_at(eye.unproject_position(combat.monsters[4].global_position + Vector3.UP))
	check(combat.target_id == 4 and combat.attacking, "tapping a monster targets it and starts the fight")
	combat.tap_at(Vector2(5, 5))
	check(combat.target_id == 4, "tapping empty ground leaves the target alone")
	eye.queue_free()
	combat.attacking = false

	# The HUD shows own life.
	world.deliver({"op": "hit", "src": "m3", "dst": "p7", "amount": 40, "crit": false, "dodged": false, "hp": 210, "max": 260})
	combat.app_tick(0.016, app)
	var hp_orb = app.ui.find_children("*", "Control", true, false).filter(func(n): return n.get("title") == "HP")[0]
	check(is_equal_approx(hp_orb.value, 210.0 / 260.0), "the HP orb shows current life")

	# Experience and levels: the bar, its level label and the level-up announcement.
	world.deliver({"op": "xp", "gain": 50, "level": 2, "xp": 80, "next": 283})
	combat.app_tick(0.016, app)
	check(is_equal_approx(combat._xp_fill.size.x, combat._xp_track.size.x * 80.0 / 283.0) and combat._xp_track.size.y == 6 and combat._xp_label.text.contains("80 / 283"), "the XP bar follows earned XP and stays thin")
	check(combat._ui.find_children("*", "Label", true, false).any(func(label): return label.text == "+50 XP"), "earned XP floats above the player")
	world.deliver({"op": "level", "who": "p7", "level": 3, "hp": 262, "max": 262})
	world.deliver({"op": "xp", "gain": 210, "level": 3, "xp": 7, "next": 520})
	combat.app_tick(0.016, app)
	check(combat.level == 3 and combat.max_hp == 262 and combat._notice.text.contains("level 3"), "a level-up updates life and says so")
	check(combat._xp_label.text.begins_with("Lv 3") and is_equal_approx(hp_orb.value, 1.0), "the XP label shows the new level and the HP orb is full")
	check(combat.target_id == 4 and combat._target_name.text.begins_with("Lv 1 Rust Hound"), "the target frame shows the monster level")

	# Floating text stays in the open middle of the screen and goes away.
	check(combat._floaters.all(func(f): return Rect2(Combat.FLOAT_AREA.position, Combat.FLOAT_AREA.size + Vector2(1, 1)).encloses(Rect2(f["label"].position, f["label"].get_combined_minimum_size()))), "floating text stays clear of the HUD panels")
	for _frame in 20:
		combat.app_tick(0.1, app)
	check(combat._floaters.is_empty(), "floating text fades away")
	# HUD pieces do not overlap each other.
	var attack_button: Button = combat._ui.find_children("*", "Button", true, false).filter(func(b): return b.text == "ATTACK")[0]
	var jump_button: Button = app.ui.find_children("*", "Button", true, false).filter(func(b): return b.text == "JUMP")[0]
	check(not attack_button.get_global_rect().intersects(jump_button.get_global_rect()), "ATTACK does not cover JUMP")
	check(combat._xp_track.get_global_rect().end.y <= preload("res://scripts/screens/hud_layout.gd").bar_rect(combat._ui.get_viewport_rect().size).position.y, "the XP bar sits above the action bar")

	# Death: movement stops, the respawn button waits, then asks the server.
	world.deliver({"op": "die", "who": "p7"})
	check(combat.dead and not app.movement_enabled and combat._death_panel.visible, "death stops movement and shows the respawn panel")
	combat.app_tick(1.0, app)
	check(combat._respawn_button.disabled, "respawn waits for the server's delay")
	for _frame in 5:
		combat.app_tick(1.0, app)
	check(not combat._respawn_button.disabled, "respawn becomes available")
	combat._respawn()
	check(world.ops("respawn").size() == 1, "respawn is requested")
	world.deliver({"op": "respawned", "hp": 260, "max": 260})
	check(not combat.dead and app.movement_enabled and not combat._death_panel.visible, "respawn restores movement")

	# A killed monster disappears; going offline clears everything; a new session rejoins.
	world.deliver({"op": "die", "who": "m3"})
	check(not combat.monsters.has(3), "dead monsters are removed")
	world.online = false
	combat.app_tick(0.016, app)
	check(combat.monsters.is_empty() and not is_instance_valid(combat._ui), "offline clears monsters and the HUD")
	check(combat._border == null, "offline removes the safe-zone outline")
	world.online = true
	world.session = 2
	combat.app_tick(0.016, app)
	check(world.ops("join").size() == 2, "a new world session joins combat again")
	if failures == 0:
		print("PASS: combat client targeting, attacks, hits, life, death and respawn")
	quit(0 if failures == 0 else 1)
