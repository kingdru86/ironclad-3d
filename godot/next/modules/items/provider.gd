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
## Item views carry "icon" (a texture path) when there is art for them.
##
## Events it publishes:  items.bag {gold, capacity, slots}   items.notice {text}
##                       items.drops {list}   items.worn {slots, bp}
##                       actor.hold {key: "local", model} (the worn weapon's model, for actor-motion)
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
}
const HudLayout := preload("res://scripts/screens/hud_layout.gd")
## How close you must be for the PICK UP button (the server allows a little more, for lag).
const REACH := 3.5
const BEAM_HEIGHT := 2.4
## Icon art per gear slot; a weapon picks its icon by kind. Slots with no art yet show text.
const ICONS := "res://modules/items/icons/%s.png"
const SLOT_ICONS := {"head": "helmet", "chassis": "chest", "hands": "gauntlets", "drive": "boots", "module": "amulet"}
const RANGED_KINDS := ["pulse", "rail", "scatter", "bow"]
## The model the player holds for a worn melee weapon (bows and staves have none yet).
const SWORD_MODEL := "res://modules/items/models/sword.glb"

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


func module_enable(manager) -> bool:
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
	return true


func module_disable(_manager) -> bool:
	_show_ground([])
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
		if _session != -1:
			_reset()
		return
	if _session != _world.session:
		_reset()
		_session = _world.session
		_world.send(CHANNEL, {"op": "join"})
	_update_pickup()


func _world_provider():
	if world_override != null:
		return world_override
	if _app == null or _app.module_manager.get_state("world-network") != "enabled":
		return null
	return _app.module_manager.modules.get("world-network", {}).get("provider")


func _reset() -> void:
	_session = -1
	_show_ground([])
	if not worn.is_empty():
		_publish("actor.hold", {"key": "local", "model": ""})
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
			_publish("actor.hold", {"key": "local", "model": held_model(worn)})
		"picked":
			_publish("items.notice", {"text": "Picked up %s" % str(message.get("name", "an item"))})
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
		_world.send(CHANNEL, {"op": "equip", "slot": int(payload.get("slot", -1))})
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
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#0d0b0acc")
	style.border_color = Color("#c99342")
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	for state in ["normal", "hover", "pressed"]:
		pickup_button.add_theme_stylebox_override(state, style)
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
static func held_model(slots: Dictionary) -> String:
	var weapon: Variant = slots.get("weapon")
	if not weapon is Dictionary:
		return ""
	if str(weapon.get("kind", "")) == "staff" or RANGED_KINDS.has(str(weapon.get("kind", ""))):
		return ""
	return SWORD_MODEL if ResourceLoader.exists(SWORD_MODEL) else ""


# --- icons ----------------------------------------------------------------------

## The icon art for a piece of gear (by its slot, and a weapon by its kind), or "" when there is none.
static func icon_for(entry: Dictionary) -> String:
	if entry.get("type") != "gear":
		return ""
	var slot := str(entry.get("gear_slot", ""))
	var name := ""
	if slot == "weapon":
		var kind := str(entry.get("kind", ""))
		name = "staff" if kind == "staff" else ("bow" if RANGED_KINDS.has(kind) else "sword")
	else:
		name = str(SLOT_ICONS.get(slot, ""))
	if name.is_empty():
		return ""
	var path := ICONS % name
	return path if ResourceLoader.exists(path) else ""


## Adds "icon" (a texture path) to an item view, so any screen can draw it.
static func _add_icon(entry: Dictionary) -> void:
	var path := icon_for(entry)
	if not path.is_empty():
		entry["icon"] = path
