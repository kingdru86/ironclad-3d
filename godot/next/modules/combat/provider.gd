extends RefCounted
## Combat, client side. Shows the monsters the server reports near the player, lets the
## player pick a target and attack it, and shows what happened: life bars, floating damage
## numbers, refusals, death and respawn. The server decides every outcome; this module
## only asks to attack and draws the answers.
##
## Rides on the world-network module's connection (channel "combat"); without it, or while
## the world is offline, it shows nothing.
##
## Controls: Tab picks the next monster (nearest first), F or 1 starts attacking the
## target and keeps swinging on the class interval until it dies, the player picks
## another one or presses Esc. The ATTACK button does the same on touch screens.
##
## Called by the app every frame through the generic hook app_tick(delta, app).

const MonsterAvatar := preload("res://modules/combat/monster_avatar.gd")
const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const HudLayout := preload("res://scripts/screens/hud_layout.gd")

const CHANNEL := "combat"
## Without a target, attacking picks the nearest monster within this distance.
const AUTO_TARGET_M := 30.0
const NOTICE_SECONDS := 1.6
const WARNING_SECONDS := 4.5
## Floating combat text stays inside this part of the screen, clear of the top status line,
## the side panels and the action bar.
const FLOAT_AREA := Rect2(300, 170, 690, 420)
const REASONS := {
	"range": "Too far away",
	"cooldown": "Not ready yet",
	"safe": "No fighting inside the city walls",
	"target": "No target",
	"dead": "You are defeated",
	"energy": "Not enough MP",
	"class": "Your class cannot cast that",
	"unlearned": "You have not learned that spell yet",
	"skill": "Unknown skill",
	"points": "No attribute points to spend",
	"attribute": "Unknown attribute",
	"rebirth": "Your level is too low to be reborn",
}

var _app
var _world
var _session := -1
var ready_info: Dictionary = {}
## monster id -> MonsterAvatar
var monsters: Dictionary = {}
var target_id := -1
## Kinds that are never targeted (the town guards keep the peace and cannot be fought).
const UNTARGETABLE := ["town_guard"]
## Tap or click on a monster: how close (in 720p pixels) and how short a press counts.
const TAP_PIXELS := 56.0
const TAP_MOVE_PIXELS := 14.0
const TAP_MS := 450
var _tap := {}
var attacking := false
var hp := 0
var max_hp := 0
var dead := false
var level := 1
var xp := 0
var xp_next := 0
var _swing_ready_in := 0.0
var _dead_for := 0.0
var _keys: Dictionary = {}
var _ui: Control
var _target_frame: PanelContainer
var _target_name: Label
var _target_bar: ProgressBar
var _notice: Label
var _notice_left := 0.0
var _death_panel: PanelContainer
var _respawn_button: Button
## The XP bar: a dark track and a purple fill, plain rectangles so they stay 6 px tall.
var _xp_track: ColorRect
var _xp_fill: ColorRect
## Floating combat text drawn on the HUD: [{"label", "world", "height", "age", "life"}].
var _floaters: Array = []
var _xp_label: Label
## Glowing strips on the ground along the edge of the safe zone.
var _border: Node3D


var _events

func module_enable(_manager) -> bool:
	if _manager != null:
		_events = _manager.event_bus
		_events.published.connect(_on_event)
	return true


func module_disable(_manager) -> bool:
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	_reset()
	if _world != null:
		_world.unlisten(CHANNEL)
	return true


func app_tick(delta: float, app) -> void:
	_app = app
	var world = _world_provider()
	if world != _world:
		if _world != null:
			_world.unlisten(CHANNEL)
		_world = world
		if _world != null:
			_world.listen(CHANNEL, _message)
	var playing: bool = app.screen == ScreenIds.Screen.GAME
	if _world == null or not playing or not _world.is_online():
		if _session != -1 or not monsters.is_empty():
			_reset()
		return
	if _session != _world.session:
		_reset()
		_session = _world.session
		_world.send(CHANNEL, {"op": "join"})
	_build_ui()
	_handle_input()
	_swing_ready_in = maxf(_swing_ready_in - delta, 0.0)
	if attacking:
		_try_swing()
	_tick_ui(delta)


## Tests set this to a stand-in for the world-network provider.
var world_override = null


func _world_provider():
	if world_override != null:
		return world_override
	return _app.module_manager.enabled_provider("world-network")


# --- messages from the server ---------------------------------------------

func _message(message: Dictionary) -> void:
	match message.get("op", ""):
		"ready":
			ready_info = message
			if _events != null:
				_events.publish("combat.ready", message.duplicate(true))
				if message.get("spells") is Array:
					_events.publish("combat.spells", {"known": message["spells"]})
			_draw_safe_border(message.get("safe"))
			max_hp = int(message.get("life", 0))
			hp = max_hp
			_set_progress(int(message.get("level", 1)), int(message.get("xp", 0)), int(message.get("next", 0)))
		"snap":
			_apply_snapshot(message)
			_publish_snapshot(message)
		"hit":
			_show_hit(message)
		"skill":
			_show_cast(message)
		"cast":
			_publish_cast(message)
		"sheet":
			# Gear changes reach and swing speed (a weapon in hand, or bare fists).
			var stats: Variant = message.get("stats")
			if stats is Dictionary and stats.get("range") is float:
				ready_info["range"] = stats["range"]
			if _events != null:
				_events.publish("combat.sheet", message)
		"die":
			var who := str(message.get("who", ""))
			if who.begins_with("m"):
				_remove_monster(int(who.substr(1)))
			elif who == "p%d" % _world.my_id():
				_set_dead(true)
		"spells":
			if _events != null and message.get("known") is Array:
				_events.publish("combat.spells", {"known": message["known"], "learned": str(message.get("learned", ""))})
			if str(message.get("learned", "")) != "":
				_say("Spell learned!")
		"warning":
			# The town guard speaks: kept on screen longer than an ordinary notice.
			_say(str(message.get("text", "")).left(120))
			_notice_left = WARNING_SECONDS
		"denied":
			var reason := str(message.get("reason", ""))
			_say(REASONS.get(reason, "Cannot attack"))
			if reason in ["target", "safe", "dead"]:
				attacking = false
		"respawned":
			hp = int(message.get("hp", max_hp))
			max_hp = int(message.get("max", max_hp))
			_set_dead(false)
		"xp":
			_set_progress(int(message.get("level", level)), int(message.get("xp", xp)), int(message.get("next", xp_next)))
			if _app != null:
				_float_text(_app.player.global_position, "+%d XP" % int(message.get("gain", 0)), Color("#c9a0ff"), 28, 1.6)
		"level":
			var who := str(message.get("who", ""))
			var where: Variant = _position_of(who)
			if where != null:
				_float_text(where, "LEVEL %d!" % int(message.get("level", 0)), Color("#ffd36a"), 52, 3.4)
			if who == "p%d" % _world.my_id():
				hp = int(message.get("hp", hp))
				max_hp = int(message.get("max", max_hp))
				_say("Level up! You are now level %d" % int(message.get("level", level)))


## Other modules ask for things through the event bus: "combat.cast" {"id"} casts a skill; "combat.sheet_request" asks for the character sheet, answered on "combat.sheet".
func _on_event(topic: String, payload: Dictionary) -> void:
	if topic == "combat.cast":
		cast_skill(str(payload.get("id", "")))
	elif topic == "combat.sheet_request" and _world != null and _world.is_online():
		_world.send(CHANNEL, {"op": "sheet"})
	elif topic == "combat.allocate" and _world != null and _world.is_online():
		_world.send(CHANNEL, {"op": "allocate", "attribute": str(payload.get("attribute", "")), "amount": 1})
	elif topic == "combat.rebirth" and _world != null and _world.is_online():
		_world.send(CHANNEL, {"op": "rebirth"})


## Casts a skill at the current target (the server checks range, cost and cooldown).
func cast_skill(id: String) -> void:
	if _world == null or not _world.is_online():
		_say("Not connected to the world yet")
		return
	if dead:
		_say(REASONS["dead"])
		return
	## With nothing selected, aim at the nearest monster, as the attack button does.
	if not monsters.has(target_id):
		var nearest := _nearest_monster(AUTO_TARGET_M, -1)
		if nearest != -1:
			_select(nearest)
	_world.send(CHANNEL, {"op": "skill", "id": id, "target": target_id})


## Lets display modules (the combat HUD) see the snapshot and which monster is targeted.
func _publish_snapshot(message: Dictionary) -> void:
	if _events == null or not message.get("me") is Dictionary:
		return
	var picked := {}
	for row in message.get("mobs", []):
		if row is Dictionary and int(row.get("id", -1)) == target_id:
			picked = row
	_events.publish("combat.snapshot", {"me": message["me"], "target": picked})


func _apply_snapshot(message: Dictionary) -> void:
	var me: Variant = message.get("me")
	if me is Dictionary:
		hp = int(me.get("hp", hp))
		max_hp = int(me.get("max", max_hp))
		if bool(me.get("dead", false)) != dead:
			_set_dead(bool(me.get("dead", false)))
	var rows: Variant = message.get("mobs")
	if typeof(rows) != TYPE_ARRAY:
		return
	var seen := {}
	for row in rows:
		if not row is Dictionary:
			continue
		var id := int(row.get("id", -1))
		var where: Variant = _vector(row.get("p"))
		if id < 1 or where == null:
			continue
		if monsters.has(id) and monsters[id].kind != str(row.get("k", "")):
			_remove_monster(id)
		if not monsters.has(id):
			var avatar := MonsterAvatar.new(id, str(row.get("k", "")), str(row.get("n", "Monster")).substr(0, 32))
			_app.world_root.add_child(avatar)
			monsters[id] = avatar
			avatar.set_selected(id == target_id)
		monsters[id].set_target(where)
		monsters[id].sync_motion(row, _vector(row.get("focus")), _vector(row.get("face")))
		monsters[id].set_life(int(row.get("hp", 1)), int(row.get("max", 1)))
		monsters[id].level = int(row.get("lvl", 1))
		seen[id] = true
	for id in monsters.keys():
		if not seen.has(id):
			_remove_monster(id)


## The server accepted a skill: show its name over the player (and what it healed).
func _show_cast(message: Dictionary) -> void:
	var name := str(message.get("id", "")).replace("_", " ").capitalize()
	var healed := int(message.get("healed", 0))
	var text := "%s  +%d" % [name, healed] if healed > 0 else name
	_float_text(_app.player.global_position + Vector3(0, 0.6, 0), text, Color("#8fe3ff"), 30, 1.8)


## Tells display modules (the effects) that a skill was cast near the player:
## "combat.cast_seen" {"id", "level", "src", "dst", "from", "to"}, where `from` and `to` are the
## caster's and target's feet, and "caster" is the player's own node when they cast it.
func _publish_cast(message: Dictionary) -> void:
	var src := str(message.get("src", ""))
	var dst := str(message.get("dst", src))
	var from: Variant = _position_of(src)
	var to: Variant = _position_of(dst)
	if _events == null or from == null or to == null:
		return
	var seen := {"id": str(message.get("id", "")), "level": int(message.get("level", 1)), "src": src, "dst": dst, "from": from, "to": to}
	if src == "p%d" % _world.my_id():
		seen["caster"] = _app.player
	_events.publish("combat.cast_seen", seen)


func _show_hit(message: Dictionary) -> void:
	var where: Variant = _position_of(str(message.get("dst", "")))
	if where == null:
		return
	var mine := str(message.get("dst", "")) == "p%d" % _world.my_id()
	var crit := bool(message.get("crit", false))
	if bool(message.get("dodged", false)):
		_float_text(where + Vector3(randf_range(-0.4, 0.4), 0, 0), "Dodge", Color("#c6d5dc"), 22, 2.2)
	else:
		var color := Color("#ff5a5a") if mine else (Color("#ffd36a") if crit else Color.WHITE)
		_float_text(where + Vector3(randf_range(-0.4, 0.4), 0, 0), str(int(message.get("amount", 0))) + ("!" if crit else ""), color, 34 if crit else 26, 2.2)
	var source := str(message.get("src", ""))
	var target := str(message.get("dst", ""))
	_visual_event(source, "Attack", where)
	if not bool(message.get("dodged", false)) and int(message.get("amount", 0)) > 0:
		_visual_event(target, "Hurt")
	if target.begins_with("m") and monsters.has(int(target.substr(1))):
		monsters[int(target.substr(1))].set_life(int(message.get("hp", 0)), int(message.get("max", 1)))
	if mine:
		hp = int(message.get("hp", hp))
	if source == "p%d" % _world.my_id():
		_swing_ready_in = float(ready_info.get("interval", 1.0))


# --- player input -----------------------------------------------------------

func _handle_input() -> void:
	if _typing():
		return
	if _pressed(KEY_TAB):
		_cycle_target()
	if _pressed(KEY_F) or _pressed(KEY_1):
		_start_attack()
	if _pressed(KEY_ESCAPE):
		attacking = false
	_read_tap()


## Tap (phone) or left click (PC) on a monster targets it and starts fighting. A press that
## starts on a window or button, drags (looking around) or lasts long is not a tap.
func _read_tap() -> void:
	var viewport: Viewport = _app.get_viewport()
	var down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var at := viewport.get_mouse_position()
	if down and _tap.is_empty():
		var over: Control = viewport.gui_get_hovered_control()
		_tap = {"at": at, "ms": Time.get_ticks_msec(), "ui": over != null and over.mouse_filter == Control.MOUSE_FILTER_STOP}
	elif not down and not _tap.is_empty():
		var tap := _tap
		_tap = {}
		if not tap["ui"] and at.distance_to(tap["at"]) <= TAP_MOVE_PIXELS and Time.get_ticks_msec() - int(tap["ms"]) <= TAP_MS:
			tap_at(at)


## Targets and attacks the monster drawn nearest to the screen point `at`, if one is close.
func tap_at(at: Vector2) -> void:
	var camera: Camera3D = _app.get_viewport().get_camera_3d()
	if camera == null:
		return
	var reach: float = TAP_PIXELS * _app.get_viewport().get_visible_rect().size.y / 720.0
	var best := -1
	for id: int in monsters:
		var middle: Vector3 = monsters[id].global_position + Vector3.UP
		if camera.is_position_behind(middle):
			continue
		var gap := camera.unproject_position(middle).distance_to(at)
		if gap <= reach:
			best = id
			reach = gap
	if best == -1:
		return
	if monsters[best].kind in UNTARGETABLE:
		_say("The guards keep the peace here. They can't be attacked.")
		return
	_select(best)
	_start_attack()


## True once per key press (on the frame it goes down).
func _pressed(key: Key) -> bool:
	var down := Input.is_key_pressed(key)
	var was := bool(_keys.get(key, false))
	_keys[key] = down
	return down and not was


func _typing() -> bool:
	var focus: Control = _app.ui.get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


func _start_attack() -> void:
	if dead:
		_say(REASONS["dead"])
		return
	if not monsters.has(target_id):
		_select(_nearest_monster(AUTO_TARGET_M, -1))
	if not monsters.has(target_id):
		_say(REASONS["target"])
		return
	attacking = true
	_try_swing()


## Asks the server for one swing when the class interval allows; the server checks again.
func _try_swing() -> void:
	if dead or not monsters.has(target_id):
		attacking = false
		return
	if _swing_ready_in > 0.0:
		return
	var reach := float(ready_info.get("range", 2.5))
	var gap := _flat(_app.player.global_position, monsters[target_id].global_position)
	if gap > reach + 0.5:
		if _notice_left <= 0.0:
			_say(REASONS["range"])
		return
	_world.send(CHANNEL, {"op": "attack", "target": target_id})
	# Until the server's hit arrives, do not ask again; a refusal is answered with "denied".
	_swing_ready_in = float(ready_info.get("interval", 1.0))


func _cycle_target() -> void:
	var ordered: Array = monsters.keys().filter(func(id): return not monsters[id].kind in UNTARGETABLE)
	ordered.sort_custom(func(a, b): return _flat(_app.player.global_position, monsters[a].global_position) \
		< _flat(_app.player.global_position, monsters[b].global_position))
	if ordered.is_empty():
		_select(-1)
		return
	var at := ordered.find(target_id)
	_select(ordered[(at + 1) % ordered.size()])
	attacking = false


func _nearest_monster(limit: float, skip: int) -> int:
	var best := -1
	var best_gap := limit
	for id in monsters:
		var gap := _flat(_app.player.global_position, monsters[id].global_position)
		if id != skip and gap <= best_gap and not monsters[id].kind in UNTARGETABLE:
			best = id
			best_gap = gap
	return best


func _select(id: int) -> void:
	if monsters.has(target_id):
		monsters[target_id].set_selected(false)
	target_id = id
	if monsters.has(target_id):
		monsters[target_id].set_selected(true)


func _remove_monster(id: int) -> void:
	if monsters.has(id):
		monsters[id].queue_free()
		monsters.erase(id)
	if id == target_id:
		target_id = -1
		attacking = false


func _visual_event(who: String, action: String, focus: Variant = null) -> void:
	if _events == null or _world == null:
		return
	var key := "local" if who == "p%d" % _world.my_id() else who
	_events.publish("actor.action", {"key": key, "action": action, "focus": focus})


func _set_dead(value: bool) -> void:
	_visual_event("local", "Down" if value else "Idle")
	dead = value
	attacking = false
	_dead_for = 0.0
	_app.movement_enabled = not value
	if is_instance_valid(_death_panel):
		_death_panel.visible = value


func _respawn() -> void:
	_world.send(CHANNEL, {"op": "respawn"})


# --- heads-up display -------------------------------------------------------

func _build_ui() -> void:
	if is_instance_valid(_ui):
		return
	_ui = Control.new()
	_ui.name = "CombatHud"
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_app.ui.add_child(_ui)
	_target_frame = PanelContainer.new()
	var frame := _target_frame
	frame.position = Vector2(500, 56)
	frame.custom_minimum_size = Vector2(280, 58)
	frame.add_theme_stylebox_override("panel", _panel_style())
	_ui.add_child(frame)
	var column := VBoxContainer.new()
	frame.add_child(column)
	_target_name = Label.new()
	_target_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_target_name)
	_target_bar = ProgressBar.new()
	_target_bar.custom_minimum_size = Vector2(260, 14)
	_target_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#d84b55")
	_target_bar.add_theme_stylebox_override("fill", fill)
	column.add_child(_target_bar)
	_target_frame.visible = false
	var attack := Button.new()
	attack.text = "ATTACK"
	var touch: bool = _app != null and _app.touch_controls_on()
	var view: Vector2 = _ui.get_viewport_rect().size
	var attack_box := HudLayout.attack_rect(view)
	attack.position = attack_box.position if touch else Vector2(552, 532)
	attack.custom_minimum_size = attack_box.size if touch else Vector2(84, 56)
	attack.add_theme_font_size_override("font_size", 18 if touch else 14)
	attack.focus_mode = Control.FOCUS_NONE
	_dress(attack)
	attack.pressed.connect(_start_attack)
	_ui.add_child(attack)
	_notice = Label.new()
	_notice.position = Vector2(440, 122)
	_notice.custom_minimum_size = Vector2(400, 30)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_theme_font_size_override("font_size", 20)
	_notice.add_theme_color_override("font_color", Color("#ffb0a0"))
	_notice.add_theme_color_override("font_outline_color", Color("#08090b"))
	_notice.add_theme_constant_override("outline_size", 6)
	_ui.add_child(_notice)
	_death_panel = PanelContainer.new()
	_death_panel.position = Vector2(440, 260)
	_death_panel.custom_minimum_size = Vector2(400, 150)
	_death_panel.add_theme_stylebox_override("panel", _panel_style())
	_death_panel.visible = dead
	_ui.add_child(_death_panel)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_death_panel.add_child(box)
	var title := Label.new()
	title.text = "YOU WERE DEFEATED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("#e0574c"))
	title.add_theme_color_override("font_outline_color", Color("#08090b"))
	title.add_theme_constant_override("outline_size", 5)
	box.add_child(title)
	_respawn_button = Button.new()
	_respawn_button.custom_minimum_size = Vector2(240, 48)
	_respawn_button.focus_mode = Control.FOCUS_NONE
	_dress(_respawn_button)
	_respawn_button.pressed.connect(_respawn)
	box.add_child(_respawn_button)
	# Experience: a thin bar along the top of the action bar.
	_xp_track = ColorRect.new()
	_xp_track.color = Color("#0b0c0ed0")
	var bar := HudLayout.bar_rect(view)
	_xp_track.position = Vector2(bar.position.x, bar.position.y - 9.0)
	_xp_track.size = Vector2(bar.size.x, 6)
	_xp_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_xp_track)
	_xp_fill = ColorRect.new()
	_xp_fill.color = Color("#a56bff")
	_xp_fill.size = Vector2(0, 6)
	_xp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_track.add_child(_xp_fill)
	_xp_label = Label.new()
	_xp_label.position = Vector2(bar.position.x + bar.size.x * 0.5 - 90.0, bar.position.y - 30.0)
	_xp_label.custom_minimum_size = Vector2(180, 20)
	_xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_label.add_theme_font_size_override("font_size", 14)
	_xp_label.add_theme_color_override("font_color", Color("#d9c2ff"))
	_xp_label.add_theme_color_override("font_outline_color", Color("#08090b"))
	_xp_label.add_theme_constant_override("outline_size", 5)
	_ui.add_child(_xp_label)


func _tick_ui(delta: float) -> void:
	var frame: Control = _target_frame
	frame.visible = monsters.has(target_id)
	if frame.visible:
		var monster = monsters[target_id]
		_target_name.text = "Lv %d %s  •  %d / %d" % [monster.level, monster.display_name, monster.hp, monster.max_hp]
		_target_bar.max_value = monster.max_hp
		_target_bar.value = monster.hp
	_xp_fill.size.x = _xp_track.size.x * (clampf(float(xp) / xp_next, 0.0, 1.0) if xp_next > 0 else 1.0)
	_move_floaters(delta)
	_xp_label.text = "Lv %d  •  %d / %d XP" % [level, xp, xp_next] if xp_next > 0 else "Lv %d  •  MAX" % level
	_notice_left = maxf(_notice_left - delta, 0.0)
	_notice.modulate.a = clampf(_notice_left / 0.4, 0.0, 1.0)
	if dead:
		_dead_for += delta
		var wait := float(ready_info.get("respawn", 5.0)) - _dead_for
		_respawn_button.disabled = wait > 0.0
		_respawn_button.text = "RESPAWN" if wait <= 0.0 else "RESPAWN IN %d" % int(ceil(wait))
	_show_life()


## Puts this player's life into the HUD's HP orb (the level shows on the XP bar).
func _show_life() -> void:
	if max_hp <= 0:
		return
	for node in _app.ui.find_children("*", "Control", true, false):
		if node.get("title") == "HP" and node.get("value") != null:
			node.value = clampf(float(hp) / max_hp, 0.0, 1.0)
			node.queue_redraw()


func _say(text: String) -> void:
	if is_instance_valid(_notice):
		_notice.text = text
		_notice_left = NOTICE_SECONDS


## Dresses a button in the app's in-game look (core `game_style`), when the app has one.
func _dress(button: Button) -> void:
	var look = _app.get("game_style") if _app != null else null
	if look != null:
		look.button(button)


func _panel_style() -> StyleBox:
	var look = _app.get("game_style") if _app != null else null
	if look != null:
		return look.window_style(12)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#0d2437e8")
	style.border_color = Color("#d9a957")
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	return style


func _reset() -> void:
	for avatar in monsters.values():
		if is_instance_valid(avatar):
			avatar.queue_free()
	monsters.clear()
	target_id = -1
	attacking = false
	_session = -1
	if dead and _app != null:
		_visual_event("local", "Idle")
		_app.movement_enabled = true
	dead = false
	if is_instance_valid(_ui):
		_ui.queue_free()
	_ui = null
	_floaters.clear()
	if is_instance_valid(_border):
		_border.queue_free()
	_border = null


func _position_of(who: String) -> Variant:
	if who.begins_with("m"):
		var avatar = monsters.get(int(who.substr(1)))
		return avatar.global_position if avatar != null and is_instance_valid(avatar) else null
	if who == "p%d" % _world.my_id():
		return _app.player.global_position
	return _world.position_of_other(int(who.substr(1))) if who.begins_with("p") else null


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _vector(value: Variant) -> Variant:
	if typeof(value) != TYPE_ARRAY or value.size() != 3:
		return null
	for item in value:
		if typeof(item) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(item)):
			return null
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


## Outlines the safe zone on the ground (clipped to the walkable town) so players can see
## where fighting starts.
func _draw_safe_border(safe: Variant) -> void:
	if is_instance_valid(_border):
		_border.queue_free()
	_border = null
	if not safe is Dictionary:
		return
	var center: Variant = safe.get("center")
	var half := float(safe.get("half_extent", 0.0))
	if typeof(center) != TYPE_ARRAY or center.size() != 2 or not is_finite(half) or half <= 0.0:
		return
	var reach: float = _app.player.bounds.end.x if _app.player.bounds.has_area() else 1000.0
	var low := Vector2(maxf(float(center[0]) - half, -reach), maxf(float(center[1]) - half, -reach))
	var high := Vector2(minf(float(center[0]) + half, reach), minf(float(center[1]) + half, reach))
	if low.x >= high.x or low.y >= high.y:
		return
	_border = Node3D.new()
	_border.name = "SafeZoneBorder"
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#7fd6ff")
	material.emission_enabled = true
	material.emission = Color("#7fd6ff")
	material.emission_energy_multiplier = 0.8
	var width := 0.12
	var edges := [
		[Vector3((low.x + high.x) / 2, 0.05, low.y), Vector3(high.x - low.x, 0.04, width)],
		[Vector3((low.x + high.x) / 2, 0.05, high.y), Vector3(high.x - low.x, 0.04, width)],
		[Vector3(low.x, 0.05, (low.y + high.y) / 2), Vector3(width, 0.04, high.y - low.y)],
		[Vector3(high.x, 0.05, (low.y + high.y) / 2), Vector3(width, 0.04, high.y - low.y)]]
	for edge in edges:
		var strip := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = edge[1]
		strip.mesh = mesh
		strip.material_override = material
		strip.position = edge[0]
		_border.add_child(strip)
	_app.world_root.add_child(_border)


func _set_progress(new_level: int, new_xp: int, next: int) -> void:
	level = maxi(new_level, 1)
	xp = maxi(new_xp, 0)
	xp_next = maxi(next, 0)


## A short text that rises and fades above `where`, drawn on the HUD where that point
## appears on screen and kept inside FLOAT_AREA.
func _float_text(where: Vector3, text: String, color: Color, font_size: int, height: float) -> void:
	if not is_instance_valid(_ui):
		return
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("#0d2437"))
	label.add_theme_constant_override("outline_size", 8)
	_ui.add_child(label)
	_floaters.append({"label": label, "world": where, "height": height, "age": 0.0, "life": 1.3})
	_move_floaters(0.0)


## Rises, fades and finally removes the floating texts.
func _move_floaters(delta: float) -> void:
	var camera: Camera3D = _ui.get_viewport().get_camera_3d() if is_instance_valid(_ui) else null
	for floater in _floaters.duplicate():
		var label: Label = floater["label"]
		floater["age"] += delta
		if not is_instance_valid(label) or floater["age"] >= floater["life"]:
			if is_instance_valid(label):
				label.queue_free()
			_floaters.erase(floater)
			continue
		var progress: float = floater["age"] / floater["life"]
		var point: Vector3 = floater["world"] + Vector3.UP * floater["height"]
		if camera == null or camera.is_position_behind(point):
			label.visible = false
			continue
		label.visible = true
		var screen := camera.unproject_position(point) - label.get_combined_minimum_size() / 2.0 + Vector2(0, -60.0 * progress)
		label.position = screen.clamp(FLOAT_AREA.position, FLOAT_AREA.end - label.get_combined_minimum_size())
		label.modulate.a = clampf((1.0 - progress) / 0.5, 0.0, 1.0)
