extends RefCounted
## Items, client side. Keeps the newest copy of the player's bag that the server sent and tells
## the rest of the game about it. The server owns the bag; this module only asks to use or discard.
##
## Rides on the world-network connection (channel "items"). Called every frame by the app through
## the generic hook app_tick(delta, app).
##
## Loot on the ground: the server sends the drops near you about once a second. Each shows as a
## beam of light in its rarity colour with its name above it; within reach a PICK UP button (or E)
## asks the server for the nearest one you may take.
##
## Remains: when someone dies, their items lie in their remains (a dark marker with their name).
## Within reach a LOOT button opens the remains: TAKE one item or TAKE ALL. When you die you are
## told how many items dropped and for how long.
##
## Item views carry "icon" (a texture path) when there is art for them.
##
## Events it publishes:  items.bag {gold, capacity, slots}   items.notice {text}
##                       items.drops {list}   items.worn {slots, bp}
##                       actor.hold {key: "local", hand, model, grip} (the worn weapon's and off-hand's
##                       models and how they are held, for actor-motion)
## Events it listens to: items.request {}   items.use {slot}   items.discard {slot, qty}
##                       items.pickup {drop}   items.equip {slot}   items.unequip {worn}

const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const CHANNEL := "items"
const REASONS := {
	"slot": "Nothing in that slot",
	"use": "That cannot be used",
	"unavailable": "Cannot use that right now",
	"busy": "Too fast",
	"op": "Not available",
	"full": "Your bag is full",
	"far": "Move closer to pick that up",
	"gone": "That is gone",
	"not_yours": "Someone else gets first pick for a minute",
	"not_gear": "Only gear can be worn",
	"class": "Your class cannot wear that",
	"empty": "Nothing is worn there",
	"hands": "Both hands are full: a two-handed weapon takes both",
}
const HudLayout := preload("res://scripts/screens/hud_layout.gd")
## How close you must be for the PICK UP button (the server allows a little more, for lag).
const REACH := 3.5
const BEAM_HEIGHT := 2.4
## Art is found by name, so new icons and models work as soon as their file is added:
## icons/<kind>.png for a weapon or off-hand, icons/<slot art name>.png for armour (no art: text);
## models/<kind>.glb is held in the hand (right for the weapon, left for the off-hand).
const ICONS := "res://modules/items/icons/%s.png"
const MODELS := "res://modules/items/models/%s.glb"
## Armour slots whose art has another name (every other slot's art is named after the slot).
const SLOT_ICONS := {"head": "helmet", "chassis": "chest", "hands": "gauntlets", "drive": "boots", "module": "amulet"}
## Faint markers for empty equipment slots: icons/slots/<name>.png, named after the slot it marks.
const MARKERS := "res://modules/items/icons/slots/%s.png"
const MARKER_NAMES := {"chassis": "chest", "drive": "boots", "module": "amulet"}
## Until a weapon kind has its own art it borrows its family's: bows, staves, otherwise the sword.
const BOW_KINDS := ["bow", "crossbow"]
const STAFF_KINDS := ["staff", "wand"]
const SWORD_MODEL := "res://modules/items/models/sword.glb"
## Kinds held standing up (actor-motion's "upright" grip) instead of pointing ahead like a sword.
const UPRIGHT_KINDS := ["crossbow", "quiver"]
## What a fallen player leaves behind (base centre, sitting on the ground).
const LOOT_SACK := "res://modules/items/models/loot_sack.glb"
## Kinds with their own actor-motion grip: orbs float above the open left palm, tomes float open,
## bows are carried standing straight up in the closed hand, staves and glaives in both hands.
const KIND_GRIPS := {"orb": "float", "tome": "float_read", "bow": "stand", "staff": "two_hand", "glaive": "two_hand"}
## Kinds that may have their own floating model (<kind>_float.glb: a bare orb, an open tome).
const FLOAT_KINDS := ["orb", "tome"]

var gold: int = 0
var capacity: int = 0
## [{"slot", "id", "name", "qty", "rarity", "color", "bp", ...}] in bag order.
var slots: Array = []
## What is worn: slot id -> gear view, and the total Battle Power of it.
var worn: Dictionary = {}
var worn_bp: int = 0
## Tests set this to a stand-in for the world-network provider.
var world_override = null

var _events
var _app
var _world
var _session := -1
## Drop id -> {"data", "node"} for the loot shown on the ground.
var ground: Dictionary = {}
var pickup_button: Button
var _nearest := -1
## Remains id -> {"data", "node"} on the ground, the LOOT button, the open remains and its panel.
var graves: Dictionary = {}
var loot_button: Button
var loot_panel: PanelContainer
var open_remains := -1
var _nearest_grave := -1
var _toast: Label
var _toast_left := 0.0


func module_enable(manager) -> bool:
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
		# Other modules (the identity showcase) ask which model a set of worn gear puts in hand.
		if manager.has_method("register_ui"):
			manager.register_ui("items", "items.held_model", func(context): return held_model(context.get("slots", {}) if context.get("slots") is Dictionary else {}))
			# The feed shows item artwork: {"slot", "kind"} -> the item's icon texture, or null.
			manager.register_ui("items", "items.icon", func(context):
				var path := icon_for({"type": "gear", "gear_slot": str(context.get("slot", "")), "kind": str(context.get("kind", ""))})
				return load(path) if not path.is_empty() else null)
			# The character sheet's empty slots: {"slot"} -> a faint marker texture, or null.
			manager.register_ui("items", "items.slot_marker", func(context):
				var path := slot_marker(str(context.get("slot", "")))
				return load(path) if not path.is_empty() else null)
	return true


func module_disable(_manager) -> bool:
	_show_ground([])
	_show_graves([])
	_close_loot()
	for node in [loot_button, _toast]:
		if is_instance_valid(node):
			node.queue_free()
	loot_button = null
	_toast = null
	if is_instance_valid(pickup_button):
		pickup_button.queue_free()
	pickup_button = null
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	_reset()
	if _world != null:
		_world.unlisten(CHANNEL)
		_world = null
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
	if _world == null or app.screen != ScreenIds.Screen.GAME or not _world.is_online():
		if _session != -1:
			_reset()
		return
	if _session != _world.session:
		_reset()
		_session = _world.session
		_world.send(CHANNEL, {"op": "join"})
	_update_pickup()
	_update_loot(delta)


func _world_provider():
	if world_override != null:
		return world_override
	if _app == null or _app.module_manager.get_state("world-network") != "enabled":
		return null
	return _app.module_manager.provider_of("world-network")


func _reset() -> void:
	_session = -1
	_show_ground([])
	_show_graves([])
	_close_loot()
	if not worn.is_empty():
		_publish("actor.hold", {"key": "local", "model": ""})
		_publish("actor.hold", {"key": "local", "hand": "left", "model": ""})
	worn = {}
	worn_bp = 0
	gold = 0
	capacity = 0
	slots = []
	_publish("items.bag", snapshot())


func snapshot() -> Dictionary:
	return {"gold": gold, "capacity": capacity, "slots": slots.duplicate(true)}


func _message(message: Dictionary) -> void:
	match str(message.get("op", "")):
		"bag":
			gold = int(message.get("gold", 0))
			capacity = int(message.get("capacity", 0))
			slots = message.get("slots", []) if message.get("slots") is Array else []
			for entry: Variant in slots:
				if entry is Dictionary:
					_add_icon(entry)
			_publish("items.bag", snapshot())
		"drops":
			var list: Array = message.get("list", []) if message.get("list") is Array else []
			_show_ground(list)
			_publish("items.drops", {"list": list})
		"worn":
			worn = message.get("slots", {}) if message.get("slots") is Dictionary else {}
			for entry: Variant in worn.values():
				if entry is Dictionary:
					_add_icon(entry)
			worn_bp = int(message.get("bp", 0))
			_publish("items.worn", {"slots": worn.duplicate(true), "bp": worn_bp})
			_publish("actor.hold", {"key": "local", "model": held_model(worn), "grip": grip_of(worn)})
			_publish("actor.hold", {"key": "local", "hand": "left", "model": held_model(worn, "offhand"), "grip": grip_of(worn, "offhand")})
		"remains_near":
			_show_graves(message.get("list", []) if message.get("list") is Array else [])
		"remains":
			_show_loot(message)
		"lost_items":
			toast("You died. %d items lie where you fell for %d minutes." % [int(message.get("count", 0)), int(message.get("minutes", 0))])
		"picked":
			_publish("items.notice", {"text": "Picked up %s" % str(message.get("name", "an item"))})
			toast("Picked up %s" % str(message.get("name", "an item")))
		"used":
			_publish("items.notice", {"text": "Used %s" % str(message.get("name", message.get("id", "item")))})
		"denied":
			_publish("items.notice", {"text": str(REASONS.get(str(message.get("reason", "")), "Refused"))})


func _on_event(topic: String, payload: Dictionary) -> void:
	if _world == null or not _world.is_online():
		return
	if topic == "items.request":
		_world.send(CHANNEL, {"op": "bag"})
		_publish("items.worn", {"slots": worn.duplicate(true), "bp": worn_bp})
	elif topic == "items.equip":
		var message := {"op": "equip", "slot": int(payload.get("slot", -1))}
		if payload.get("hand") == "off":
			message["hand"] = "off"
		_world.send(CHANNEL, message)
	elif topic == "items.unequip":
		_world.send(CHANNEL, {"op": "unequip", "worn": str(payload.get("worn", ""))})
	elif topic == "items.use":
		_world.send(CHANNEL, {"op": "use", "slot": int(payload.get("slot", -1))})
	elif topic == "items.pickup":
		_world.send(CHANNEL, {"op": "pickup", "drop": int(payload.get("drop", -1))})
	elif topic == "items.discard":
		_world.send(CHANNEL, {"op": "discard", "slot": int(payload.get("slot", -1)), "qty": int(payload.get("qty", 1))})


func _publish(topic: String, payload: Dictionary) -> void:
	if _events != null:
		_events.publish(topic, payload)


# --- loot on the ground ---------------------------------------------------------

## Matches the beams on the ground to the server's list: new drops appear, taken ones vanish.
func _show_ground(list: Array) -> void:
	var seen := {}
	for entry: Variant in list:
		if not entry is Dictionary or not entry.get("p") is Array or entry["p"].size() != 3:
			continue
		var id := int(entry.get("id", -1))
		seen[id] = true
		if not ground.has(id):
			ground[id] = {"data": entry, "node": _make_beam(entry)}
		else:
			ground[id]["data"] = entry
	for id: int in ground.keys():
		if not seen.has(id):
			if is_instance_valid(ground[id]["node"]):
				ground[id]["node"].queue_free()
			ground.erase(id)


func _make_beam(entry: Dictionary) -> Node3D:
	if _app == null or _app.get("world_root") == null:
		return null
	var color := Color(str(entry.get("color", "#ffffff")))
	var root := Node3D.new()
	root.name = "LootDrop%d" % int(entry.get("id", 0))
	var p: Array = entry["p"]
	root.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(color, 0.45)
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	var beam := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.06
	tube.bottom_radius = 0.16
	tube.height = BEAM_HEIGHT
	beam.mesh = tube
	beam.material_override = glow
	beam.position.y = BEAM_HEIGHT * 0.5
	root.add_child(beam)
	var piece := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.35, 0.18, 0.35)
	piece.mesh = box
	var solid := StandardMaterial3D.new()
	solid.albedo_color = color.darkened(0.3)
	solid.emission_enabled = true
	solid.emission = color
	solid.emission_energy_multiplier = 0.6
	piece.material_override = solid
	piece.position.y = 0.12
	root.add_child(piece)
	var name := Label3D.new()
	name.text = str(entry.get("name", "Item"))
	name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name.modulate = color
	name.outline_size = 8
	name.font_size = 40
	name.pixel_size = 0.006
	name.no_depth_test = true
	name.position.y = BEAM_HEIGHT + 0.3
	root.add_child(name)
	_app.world_root.add_child(root)
	return root


## Shows PICK UP while a drop you may take is within reach, naming the nearest one.
func _update_pickup() -> void:
	_nearest = -1
	var best := REACH
	var player = _app.get("player") if _app != null else null
	if player != null and is_instance_valid(player):
		for id: int in ground:
			var data: Dictionary = ground[id]["data"]
			if data.get("yours") != true:
				continue
			var p: Array = data["p"]
			var gap := Vector2(player.global_position.x - float(p[0]), player.global_position.z - float(p[2])).length()
			if gap <= best:
				best = gap
				_nearest = id
	if _nearest == -1:
		if is_instance_valid(pickup_button):
			pickup_button.visible = false
		return
	if not is_instance_valid(pickup_button):
		_make_pickup_button()
	if pickup_button == null:
		return
	var data: Dictionary = ground[_nearest]["data"]
	pickup_button.text = "PICK UP  %s" % str(data.get("name", ""))
	pickup_button.add_theme_color_override("font_color", Color(str(data.get("color", "#ffffff"))))
	var view: Vector2 = pickup_button.get_viewport_rect().size
	var bar := HudLayout.bar_rect(view)
	pickup_button.position = Vector2((view.x - pickup_button.size.x) * 0.5, bar.position.y - 150.0)
	pickup_button.visible = true


func _make_pickup_button() -> void:
	if _app == null or _app.get("ui") == null:
		return
	pickup_button = Button.new()
	pickup_button.name = "PickUp"
	pickup_button.focus_mode = Control.FOCUS_NONE
	pickup_button.custom_minimum_size = Vector2(300, HudLayout.TOUCH_MIN)
	pickup_button.size = pickup_button.custom_minimum_size
	pickup_button.add_theme_font_size_override("font_size", 16)
	_dress_button(pickup_button)
	var key := InputEventKey.new()
	key.keycode = KEY_E
	var shortcut := Shortcut.new()
	shortcut.events = [key]
	pickup_button.shortcut = shortcut
	pickup_button.shortcut_in_tooltip = false
	pickup_button.pressed.connect(pick_up_nearest)
	_app.ui.add_child(pickup_button)


## Asks the server for the nearest drop in reach (PICK UP or E).
func pick_up_nearest() -> void:
	if _nearest != -1 and _world != null and _world.is_online():
		_world.send(CHANNEL, {"op": "pickup", "drop": _nearest})


## The model the player's character holds for what is worn ("" = its own built-in blade).
static func held_model(slots: Dictionary, slot := "weapon") -> String:
	var piece: Variant = slots.get(slot)
	if not piece is Dictionary:
		return ""
	var kind := str(piece.get("kind", ""))
	# Floating foci use their own floating model once there is one (a bare orb, an open tome).
	for own: String in [MODELS % (kind + "_float"), MODELS % kind] if FLOAT_KINDS.has(kind) else [MODELS % kind]:
		if not kind.is_empty() and ResourceLoader.exists(own):
			return own
	# Melee weapons without their own model hold the sword; bows, staves and off-hands show nothing.
	if slot != "weapon" or STAFF_KINDS.has(kind) or BOW_KINDS.has(kind):
		return ""
	return SWORD_MODEL if ResourceLoader.exists(SWORD_MODEL) else ""


## The faint marker shown in an empty equipment slot, or "" when there is none.
static func slot_marker(slot: String) -> String:
	var path := MARKERS % str(MARKER_NAMES.get(slot, slot))
	return path if not slot.is_empty() and ResourceLoader.exists(path) else ""


## How the worn piece in `slot` is held: "upright" for UPRIGHT_KINDS, the grip in KIND_GRIPS (orb, tome, bow, staff, glaive),
## otherwise "" (like a sword).
static func grip_of(slots: Dictionary, slot := "weapon") -> String:
	var piece: Variant = slots.get(slot)
	if not piece is Dictionary:
		return ""
	var kind := str(piece.get("kind", ""))
	return "upright" if UPRIGHT_KINDS.has(kind) else str(KIND_GRIPS.get(kind, ""))


# --- icons ----------------------------------------------------------------------

## The icon art for a piece of gear (by its slot, and a weapon by its kind), or "" when there is none.
static func icon_for(entry: Dictionary) -> String:
	if entry.get("type") != "gear":
		return ""
	var slot := str(entry.get("gear_slot", ""))
	var kind := str(entry.get("kind", ""))
	var names: Array = []
	if slot in ["weapon", "offhand"] and not kind.is_empty():
		names.append(kind)
	if slot == "weapon":
		names.append("staff" if STAFF_KINDS.has(kind) else ("bow" if BOW_KINDS.has(kind) else "sword"))
	elif slot != "offhand" and not slot.is_empty():
		names.append(str(SLOT_ICONS.get(slot, slot)))
	for art: String in names:
		if ResourceLoader.exists(ICONS % art):
			return ICONS % art
	return ""


## Adds "icon" (a texture path) to an item view, so any screen can draw it.
static func _add_icon(entry: Dictionary) -> void:
	var path := icon_for(entry)
	if not path.is_empty():
		entry["icon"] = path


# --- remains --------------------------------------------------------------------

func _show_graves(list: Array) -> void:
	var seen := {}
	for entry: Variant in list:
		if not entry is Dictionary or not entry.get("p") is Array or entry["p"].size() != 3:
			continue
		var id := int(entry.get("id", -1))
		seen[id] = true
		if not graves.has(id):
			graves[id] = {"data": entry, "node": _make_grave(entry)}
		else:
			graves[id]["data"] = entry
			var label: Variant = graves[id]["node"].get_node_or_null("Name") if is_instance_valid(graves[id]["node"]) else null
			if label != null:
				label.text = _grave_title(entry)
	for id: int in graves.keys():
		if not seen.has(id):
			if is_instance_valid(graves[id]["node"]):
				graves[id]["node"].queue_free()
			graves.erase(id)
			if id == open_remains:
				_close_loot()


static func _grave_title(entry: Dictionary) -> String:
	return "%s's remains (%d)" % [str(entry.get("owner", "Someone")), int(entry.get("count", 0))]


## The bag of belongings left at a grave: the loot sack model, or a plain sack when it is missing.
static func _sack() -> Node3D:
	if ResourceLoader.exists(LOOT_SACK):
		var scene: Variant = load(LOOT_SACK)
		if scene is PackedScene:
			return scene.instantiate()
	var sack := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = 0.38
	shape.height = 0.45
	sack.mesh = shape
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color("#3b2f26")
	cloth.roughness = 0.95
	sack.material_override = cloth
	sack.position.y = 0.2
	return sack


func _make_grave(entry: Dictionary) -> Node3D:
	if _app == null or _app.get("world_root") == null:
		return null
	var root := Node3D.new()
	root.name = "Remains%d" % int(entry.get("id", 0))
	var p: Array = entry["p"]
	root.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	root.add_child(_sack())
	var glow := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.04
	tube.bottom_radius = 0.12
	tube.height = 1.6
	glow.mesh = tube
	var faint := StandardMaterial3D.new()
	faint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	faint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	faint.albedo_color = Color(0.85, 0.25, 0.2, 0.35)
	glow.material_override = faint
	glow.position.y = 0.8
	root.add_child(glow)
	var name := Label3D.new()
	name.name = "Name"
	name.text = _grave_title(entry)
	name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name.modulate = Color("#e8b4a8") if entry.get("yours") == true else Color("#c9c0b8")
	name.outline_size = 8
	name.font_size = 36
	name.pixel_size = 0.006
	name.no_depth_test = true
	name.position.y = 1.9
	root.add_child(name)
	_app.world_root.add_child(root)
	return root


## LOOT shows when remains are within reach (unless PICK UP is showing); walking away closes the panel.
func _update_loot(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left -= delta
		if is_instance_valid(_toast):
			_toast.modulate.a = clampf(_toast_left, 0.0, 1.0)
	_nearest_grave = -1
	var best := REACH
	var player = _app.get("player") if _app != null else null
	if player != null and is_instance_valid(player):
		for id: int in graves:
			var p: Array = graves[id]["data"]["p"]
			var gap := Vector2(player.global_position.x - float(p[0]), player.global_position.z - float(p[2])).length()
			if gap <= best:
				best = gap
				_nearest_grave = id
	if open_remains != -1 and (not graves.has(open_remains) or _nearest_grave != open_remains):
		_close_loot()
	var show: bool = _nearest_grave != -1 and open_remains == -1 and not (is_instance_valid(pickup_button) and pickup_button.visible)
	if not show:
		if is_instance_valid(loot_button):
			loot_button.visible = false
		return
	if not is_instance_valid(loot_button):
		loot_button = _action_button("Loot", func(): open_nearest_remains())
		var key := InputEventKey.new()
		key.keycode = KEY_E
		var shortcut := Shortcut.new()
		shortcut.events = [key]
		loot_button.shortcut = shortcut
	if loot_button == null:
		return
	loot_button.text = "LOOT  " + _grave_title(graves[_nearest_grave]["data"])
	_place_action(loot_button)
	loot_button.visible = true


func open_nearest_remains() -> void:
	if _nearest_grave != -1 and _world != null and _world.is_online():
		_world.send(CHANNEL, {"op": "open_remains", "remains": _nearest_grave})


func take_from_remains(index: int) -> void:
	if open_remains != -1 and _world != null and _world.is_online():
		_world.send(CHANNEL, {"op": "take_remains", "remains": open_remains, "index": index})


## The panel listing what is in the open remains, each with TAKE, plus TAKE ALL and CLOSE.
func _show_loot(message: Dictionary) -> void:
	if _app == null or _app.get("ui") == null:
		return
	_close_loot()
	open_remains = int(message.get("id", -1))
	loot_panel = PanelContainer.new()
	loot_panel.name = "RemainsPanel"
	if _style() != null:
		_style().window(loot_panel, 14)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	loot_panel.add_child(column)
	var title := Label.new()
	var minutes := int(ceil(float(message.get("seconds_left", 0)) / 60.0))
	title.text = "%s  •  %d min left" % ["Your remains" if message.get("yours") == true else "%s's remains" % str(message.get("owner", "Someone")), minutes]
	title.add_theme_font_size_override("font_size", 18)
	if _style() != null:
		_style().label(title, "title")
	column.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(360, 260)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rows)
	for view: Variant in message.get("items", []):
		if not view is Dictionary:
			continue
		_add_icon(view)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		rows.add_child(row)
		var icon_path := str(view.get("icon", ""))
		var picture := TextureRect.new()
		picture.custom_minimum_size = Vector2(40, 40)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if not icon_path.is_empty():
			picture.texture = load(icon_path)
		row.add_child(picture)
		var name := Label.new()
		var qty := int(view.get("qty", 1))
		name.text = str(view.get("name", "?")) + ("  x%d" % qty if qty > 1 else "")
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.add_theme_color_override("font_color", Color(str(view.get("color", "#ffffff"))))
		row.add_child(name)
		var index := int(view.get("slot", -1))
		row.add_child(_small_button("TAKE", func(): take_from_remains(index)))
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	column.add_child(bottom)
	bottom.add_child(_small_button("TAKE ALL", func(): take_from_remains(-1)))
	bottom.add_child(_small_button("CLOSE", _close_loot))
	_app.ui.add_child(loot_panel)
	var view_size: Vector2 = loot_panel.get_viewport_rect().size
	loot_panel.position = Vector2((view_size.x - 384.0) * 0.5, 90.0)
	if is_instance_valid(loot_button):
		loot_button.visible = false


func _close_loot() -> void:
	if is_instance_valid(loot_panel):
		loot_panel.queue_free()
	loot_panel = null
	open_remains = -1


func _small_button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(88, 44)
	_dress_button(button)
	button.pressed.connect(action)
	return button


## A wide action button above the hotbar (PICK UP, LOOT), styled the same.
func _action_button(name: String, action: Callable) -> Button:
	if _app == null or _app.get("ui") == null:
		return null
	var button := Button.new()
	button.name = name
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(300, HudLayout.TOUCH_MIN)
	button.size = button.custom_minimum_size
	button.add_theme_font_size_override("font_size", 16)
	_dress_button(button)
	button.pressed.connect(action)
	_app.ui.add_child(button)
	return button


func _place_action(button: Button) -> void:
	var view: Vector2 = button.get_viewport_rect().size
	var bar := HudLayout.bar_rect(view)
	button.position = Vector2((view.x - button.size.x) * 0.5, bar.position.y - 150.0)


## The app's in-game look (core `game_style`), or null on a shell without one.
func _style():
	return _app.get("game_style") if _app != null else null


func _dress_button(button: Button) -> void:
	if _style() != null:
		_style().button(button)


## A short message in the middle of the screen that fades after a few seconds.
func toast(text: String) -> void:
	if _app == null or _app.get("ui") == null:
		return
	if not is_instance_valid(_toast):
		_toast = Label.new()
		_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_toast.add_theme_font_size_override("font_size", 20)
		if _style() != null:
			_style().label(_toast, "title", 6)
		_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_app.ui.add_child(_toast)
	_toast.text = text
	_toast.size = Vector2(900, 40)
	_toast.position = Vector2((_toast.get_viewport_rect().size.x - 900.0) * 0.5, 140.0)
	_toast.modulate.a = 1.0
	_toast_left = 6.0
