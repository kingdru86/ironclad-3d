extends RefCounted
## Village (client): the townsfolk of Foundry City. It joins the server's "village" channel, stands
## each person where the server says (dressed by the appearance module through "appearance.dress"),
## and lets you talk to them: tap or click someone, or walk up and press TALK (or E).
##
## Talking opens a panel with what they say and what they offer, all decided by the server:
## REST (innkeeper), CLEANSE (elder), things to BUY, your things they will BUY from you, and the
## vault (STORE and TAKE). Every button only asks; the server checks range, gold and room.
##
## Events: listens to "items.bag" for your gold. Publishes "appearance.dress" for each person and
## "village.message" with every server message, for other modules that want to react.
## Switched off, the people, the button and the panel are gone; nothing in the core changes.

const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const HudLayout := preload("res://scripts/screens/hud_layout.gd")
const Townsfolk := preload("res://modules/village/townsfolk.gd")
const CHANNEL := "village"
## Walk this close (metres, flat) for the TALK button; the server allows 6.
const TALK_RANGE_M := 5.0
const PANEL_SIZE := Vector2(560, 600)
## Tap or click on a person: how close (in 720p pixels) and how short a press counts.
const TAP_PIXELS := 60.0
const TAP_MOVE_PIXELS := 14.0
const TAP_MS := 450
const REASONS := {
	"busy": "One moment.",
	"far": "Step a little closer.",
	"npc": "There is nobody by that name here.",
	"service": "They don't offer that.",
	"buys": "They don't buy things.",
	"item": "That is not for sale any more.",
	"gold": "You do not have enough gold.",
	"full": "Your bag is full.",
	"vault_full": "Your vault is full.",
	"slot": "That is not in your bag any more.",
	"unsellable": "They won't buy that.",
	"class": "That spell is not for your class.",
	"level": "You need a higher level for that spell.",
	"known": "You already know that spell.",
	"spell": "There is no such spell.",
	"unavailable": "That is not available right now.",
}

## Person id -> Townsfolk node.
var people: Dictionary = {}
## The last "talk" message, while the panel is open.
var talk: Dictionary = {}
var gold := 0
var panel: PanelContainer
var talk_button: Button
var world_override = null
var _events
var _app
var _world
var _session := -1
var _nearest := ""
var _tap := {}
var _status: Label


func module_enable(manager) -> bool:
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
	return true


func module_disable(_manager_arg) -> bool:
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	_clear()
	if _world != null:
		_world.unlisten(CHANNEL)
		_world = null
	return true


func app_tick(_delta: float, app) -> void:
	_app = app
	var world = _world_provider()
	if world != _world:
		if _world != null:
			_world.unlisten(CHANNEL)
		_world = world
		if _world != null:
			_world.listen(CHANNEL, _message)
	if _world == null or app.screen != ScreenIds.Screen.GAME or not _world.is_online():
		_clear()
		return
	if _session != _world.session:
		_clear()
		_session = _world.session
		_world.send(CHANNEL, {"op": "join"})
	_update_nearest()
	_read_tap()


func _world_provider():
	if world_override != null:
		return world_override
	if _app == null or _app.module_manager.get_state("world-network") != "enabled":
		return null
	return _app.module_manager.provider_of("world-network")


## Forgets the people, the button and the panel (leaving the game, a new connection, switched off).
func _clear() -> void:
	_session = -1
	close_panel()
	for person in people.values():
		if is_instance_valid(person):
			person.queue_free()
	people.clear()
	if is_instance_valid(talk_button):
		talk_button.queue_free()
	talk_button = null
	_nearest = ""


func send(message: Dictionary) -> bool:
	if _world == null or not _world.is_online():
		return false
	return _world.send(CHANNEL, message)


func _message(message: Dictionary) -> void:
	match str(message.get("op", "")):
		"npcs":
			if message.get("list") is Array:
				_place(message["list"])
		"talk":
			talk = message.duplicate(true)
			_show_talk()
		"done":
			say(str(message.get("text", "")))
		"denied":
			say(str(REASONS.get(str(message.get("reason", "")), "They can't do that.")))
	if _events != null:
		_events.publish("village.message", message.duplicate(true))


func _on_event(topic: String, payload: Dictionary) -> void:
	if topic == "items.bag" and (payload.get("gold") is int or payload.get("gold") is float):
		gold = int(payload["gold"])
		_refresh_gold()


# --- the people --------------------------------------------------------------------

func _place(list: Array) -> void:
	if _app == null or _app.get("world_root") == null:
		return
	for row in list:
		if not (row is Dictionary and row.get("at") is Array and (row["at"] as Array).size() == 2):
			continue
		var id := str(row.get("id", ""))
		if id.is_empty() or people.has(id):
			continue
		var at := Vector3(float(row["at"][0]), 0.0, float(row["at"][1]))
		var shown_name := str(row.get("name", id)).substr(0, 40)
		var role := str(row.get("role", "")).substr(0, 24)
		var person := Townsfolk.new(id, shown_name, role, at, deg_to_rad(float(row.get("facing", 0.0))))
		_app.world_root.add_child(person)
		people[id] = person
		if _events != null:
			var look: Variant = row.get("look")
			_events.publish("appearance.dress", {"key": Townsfolk.key_for(id), "look": look if look is Dictionary else {}})


static func flat_gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _update_nearest() -> void:
	var best := ""
	if is_instance_valid(_app.get("player")):
		var here: Vector3 = _app.player.global_position
		var closest := TALK_RANGE_M
		for id: String in people:
			var gap := flat_gap(here, people[id].global_position)
			if gap <= closest:
				closest = gap
				best = id
	_nearest = best
	# Walking away ends the conversation.
	var with := str(talk.get("npc", ""))
	if is_instance_valid(panel) and people.has(with) and is_instance_valid(_app.get("player")) \
			and flat_gap(_app.player.global_position, people[with].global_position) > TALK_RANGE_M + 3.0:
		close_panel()
	var show := not best.is_empty() and not is_instance_valid(panel)
	if not show:
		if is_instance_valid(talk_button):
			talk_button.visible = false
		return
	if not is_instance_valid(talk_button):
		_make_talk_button()
	if talk_button == null:
		return
	talk_button.text = "TALK  " + people[best].display_name.to_upper()
	var view: Vector2 = talk_button.get_viewport_rect().size
	# Just above where PICK UP and LOOT sit, so the three never cover each other.
	var above_bar: float = HudLayout.bar_rect(view).position.y - 150.0 - HudLayout.TOUCH_MIN - HudLayout.GAP
	talk_button.position = Vector2((view.x - talk_button.size.x) * 0.5, above_bar)
	talk_button.visible = true


func _make_talk_button() -> void:
	if _app.get("ui") == null:
		return
	talk_button = Button.new()
	talk_button.name = "TalkButton"
	talk_button.focus_mode = Control.FOCUS_NONE
	talk_button.custom_minimum_size = Vector2(300, HudLayout.TOUCH_MIN)
	talk_button.size = talk_button.custom_minimum_size
	talk_button.add_theme_font_size_override("font_size", 16)
	if _app.get("game_style") != null:
		_app.game_style.button(talk_button)
	var key := InputEventKey.new()
	key.keycode = KEY_E
	var shortcut := Shortcut.new()
	shortcut.events = [key]
	talk_button.shortcut = shortcut
	talk_button.shortcut_in_tooltip = false
	talk_button.pressed.connect(func(): talk_to(_nearest))
	_app.ui.add_child(talk_button)


## Asks `id` what they have to say. False when there is no such person or no connection.
func talk_to(id: String) -> bool:
	if not people.has(id):
		return false
	return send({"op": "talk", "npc": id})


func _read_tap() -> void:
	var viewport: Viewport = _app.get_viewport() if _app.has_method("get_viewport") else null
	if viewport == null:
		return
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


## The person drawn nearest to `at` on screen (within TAP_PIXELS) and in reach, asked to talk.
## Their id, or "".
func tap_at(at: Vector2) -> String:
	var camera: Camera3D = _app.get_viewport().get_camera_3d()
	if camera == null:
		return ""
	var reach: float = TAP_PIXELS * _app.get_viewport().get_visible_rect().size.y / 720.0
	var best := ""
	for id: String in people:
		var middle: Vector3 = people[id].global_position + Vector3.UP
		if camera.is_position_behind(middle):
			continue
		var gap := camera.unproject_position(middle).distance_to(at)
		if gap <= reach:
			reach = gap
			best = id
	# Only people within talking range answer a tap; farther away it falls through to the world.
	if best.is_empty() or not is_instance_valid(_app.get("player")) \
			or flat_gap(_app.player.global_position, people[best].global_position) > TALK_RANGE_M + 1.0:
		return ""
	talk_to(best)
	return best


# --- the panel ---------------------------------------------------------------------

func _show_talk() -> void:
	if not people.has(str(talk.get("npc", ""))):
		return
	if not is_instance_valid(panel) and not _open_panel():
		return
	for id: String in people:
		people[id].set_selected(id == talk["npc"])
	var body: VBoxContainer = panel.find_child("Body", true, false)
	for child in body.get_children():
		child.queue_free()
	(panel.find_child("Title", true, false) as Label).text = str(talk.get("name", "")).to_upper()
	(panel.find_child("Role", true, false) as Label).text = str(talk.get("role", ""))
	var line := _label("“%s”" % str(talk.get("line", "")), "text")
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(line)
	var services: Array = talk.get("services", []) if talk.get("services") is Array else []
	var npc := str(talk["npc"])
	if "rest" in services:
		body.add_child(_row("Rest by the fire: full life and MP.", "REST", {"op": "rest", "npc": npc}))
	if "cleanse" in services:
		body.add_child(_row("Ask for a blessing: lifts burns, poison and curses.", "CLEANSE", {"op": "cleanse", "npc": npc}))
	_section(body, "FOR SALE", talk.get("stock"), func(row): return _row(_priced(row), "BUY",
			{"op": "buy", "npc": npc, "item": str(row.get("id", ""))}))
	_section(body, "THEY WILL BUY", talk.get("offers"), func(row): return _row(_priced(row), "SELL",
			{"op": "sell", "npc": npc, "slot": int(row.get("slot", -1))}))
	if talk.get("spells") is Array:
		_section(body, "SPELLS", talk["spells"], func(row): return _spell_row(row, npc), "There is nothing I can teach your class yet.")
	if talk.get("vault") is Array:
		_section(body, "YOUR VAULT", talk["vault"], func(row): return _row(str(row.get("name", "")), "TAKE",
				{"op": "retrieve", "npc": npc, "index": int(row.get("index", -1))}), "Nothing stored yet.")
		_section(body, "STORE FROM YOUR BAG", talk.get("bag"), func(row): return _row(str(row.get("name", "")), "STORE",
				{"op": "store", "npc": npc, "slot": int(row.get("slot", -1))}), "Your bag is empty.")
	_refresh_gold()


## A spell the Elder teaches: LEARN, or a note when it is already known.
func _spell_row(row: Dictionary, npc: String) -> HBoxContainer:
	var price := int(row.get("gold", 0))
	var text := "%s  (Lv %d)  —  %s" % [str(row.get("name", "")), int(row.get("level", 1)), "free" if price == 0 else "%d gold" % price]
	if row.get("known", false):
		var learned := HBoxContainer.new()
		learned.add_child(_label(text + "   ✓ learned", "text"))
		return learned
	return _row(text, "LEARN", {"op": "learn", "npc": npc, "spell": str(row.get("id", ""))})


static func _priced(row: Dictionary) -> String:
	return "%s  —  %d gold" % [str(row.get("name", "")), int(row.get("price", 0))]


func _section(body: VBoxContainer, title: String, rows: Variant, make: Callable, empty := "") -> void:
	if not rows is Array or ((rows as Array).is_empty() and empty.is_empty()):
		return
	body.add_child(_label(title, "accent"))
	if (rows as Array).is_empty():
		body.add_child(_label(empty, "text"))
	for row in rows:
		if row is Dictionary:
			body.add_child(make.call(row))


func _row(text: String, action: String, message: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label := _label(text, "text")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)
	var button := Button.new()
	button.name = "Do_" + action
	button.text = action
	button.custom_minimum_size = Vector2(110, 48)
	button.focus_mode = Control.FOCUS_NONE
	if _app.get("game_style") != null:
		_app.game_style.button(button)
	button.pressed.connect(func(): send(message))
	row.add_child(button)
	return row


func _label(text: String, kind: String) -> Label:
	var label := Label.new()
	label.text = text
	if _app.get("game_style") != null:
		_app.game_style.label(label, kind)
	return label


func _open_panel() -> bool:
	if _app == null or _app.screen != ScreenIds.Screen.GAME or not is_instance_valid(_app.game_screens.game_hud):
		return false
	var hud: Control = _app.game_screens.game_hud
	var view: Vector2 = hud.get_viewport_rect().size
	var floor_y: float = HudLayout.bottom_top(view) - HudLayout.GAP
	var size := Vector2(minf(PANEL_SIZE.x, view.x - 24.0), minf(PANEL_SIZE.y, floor_y - 12.0))
	panel = PanelContainer.new()
	panel.name = "VillagePanel"
	panel.position = Vector2(floorf((view.x - size.x) * 0.5), maxf(12.0, floorf((floor_y - size.y) * 0.5)))
	panel.custom_minimum_size = size
	panel.size = size
	panel.z_index = 45
	_app.game_style.window(panel, 18)
	hud.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var title := _label("", "title")
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_font_override("font", _app.game_style.title_font(4))
	column.add_child(title)
	var role := _label("", "accent")
	role.name = "Role"
	role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(role)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	_status = _label("", "accent")
	_status.name = "Status"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	var close := Button.new()
	close.name = "Close"
	close.text = "GOODBYE"
	close.custom_minimum_size = Vector2(160, 48)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.focus_mode = Control.FOCUS_NONE
	_app.game_style.button(close)
	close.pressed.connect(close_panel)
	column.add_child(close)
	return true


func close_panel() -> void:
	if is_instance_valid(panel):
		panel.queue_free()
	panel = null
	_status = null
	talk = {}
	for person in people.values():
		if is_instance_valid(person):
			person.set_selected(false)


## Puts `text` on the panel's status line (your gold is shown there when nothing else is).
func say(text: String) -> void:
	if is_instance_valid(_status):
		_status.text = text


func _refresh_gold() -> void:
	if is_instance_valid(_status) and (_status.text.is_empty() or _status.text.begins_with("Gold:")):
		_status.text = "Gold: %d" % gold
