extends RefCounted
## Appearance (client), a parent module: draws every player as the look the server gives. It owns
## the bodies; its parts (skin, hair, gear, capes) each change one bit of a look.
##
## A look is a dictionary such as {"body": "male", "skin": "tan", "gear": {"chassis": [0, 2]}}.
## Drawing goes through actor-motion's events, never its code:
##   sends  actor.body {key, model}          use one of our bodies for this player
##   hears  actor.built {key, model, path}   the body stands in the world, so dress it
## Actor keys: "local" is this player, "p<id>" another one.
##
## Parts call add_part(id, part) when switched on and remove_part(id) when off, and may have:
##   option() -> Dictionary        something to pick: {"key", "title", "choices": [[id, label, Color]]}
##   dress(look, recipe)           change what is built (see wardrobe.gd for a recipe)
##   attach(model, look)           add or remove something of its own on a finished model
##   shown(key, look)              a look arrived or changed (look is {} when that player left)
##
## An option may name its creation page ("page": one of CREATION_PAGES; "body" when it has none).
##
## UI slots: "character.preview" is the turning figure beside every creation page, and
## "character.page.<order>_<page>" the choices for each of CREATION_PAGES, all given
## {"picked": Dictionary} to write into; "hud.menu.appearance" is MENU > LOOK. Switched off,
## character creation has no look pages and everyone is the usual figure.

const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const HudLayout := preload("res://scripts/screens/hud_layout.gd")
const Wardrobe := preload("res://modules/appearance/wardrobe.gd")
const Picker := preload("res://modules/appearance/picker.gd")
const CHANNEL := "looks"
const BODIES := {"male": "Male", "female": "Female"}
const BODY_PATH := "res://modules/appearance/bodies/%s_lod%d.glb"
## Beyond this many metres the lighter body is drawn.
const FAR_M := 18.0
const PANEL_SIZE := Vector2(620, 540)
## Character creation pages for the choices: page -> [order among the creation pages, title].
const CREATION_PAGES := {"body": ["20", "BODY & SKIN"], "hair": ["30", "HAIR"]}

## Town guards wear the full plate set with red (Legendary) trim and carry a sword.
const GUARD_LOOK := {"body": "male", "gear": {"head": [0, 3], "shoulders": [0, 3], "chassis": [0, 3], "arms": [0, 3],
	"hands": [0, 3], "legs": [0, 3], "drive": [0, 3]}, "hold": {"main": "sword"}, "cape": [2, 3]}
## Bandits from the camps: hooded common leather and an axe; their chief in dark mythic plate
## with leather boots and the ragged fur cape.
const BANDIT_LOOK := {"body": "male", "gear": {"head": [1, 0], "chassis": [1, 0], "arms": [1, 0], "hands": [1, 0],
	"legs": [1, 0], "drive": [1, 0]}, "hold": {"main": "axe"}}
const CHIEF_LOOK := {"body": "male", "gear": {"shoulders": [0, 4], "chassis": [0, 4], "arms": [0, 4], "hands": [1, 4],
	"legs": [0, 4], "drive": [1, 4]}, "hold": {"main": "greataxe"}, "cape": [1, 4]}
## Monster kinds that stand on a character body, and how each is dressed.
const KIND_LOOKS := {"town_guard": GUARD_LOOK, "bandit": BANDIT_LOOK, "bandit_chief": CHIEF_LOOK}

var wardrobe := Wardrobe.new()
var parts: Dictionary = {}
## Actor key -> look, and actor key -> the model it stands on.
var looks: Dictionary = {}
var models: Dictionary = {}
## What was picked when the character was made, sent when joining.
var picked: Dictionary = {}
var panel: PanelContainer
var world_override = null
var _events
var _app
var _world
var _session := -1
## Actor keys waiting to be dressed: one a frame, so a crowd arriving never stalls the game.
var _waiting: Array = []


func module_enable(manager) -> bool:
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
		manager.register_ui("appearance", "character.preview", func(context): return Picker.new(self, context.get("picked", {}), null, []))
		for page: String in CREATION_PAGES:
			manager.register_ui("appearance", "character.page.%s_%s" % [CREATION_PAGES[page][0], page], func(context): return _creation_page(page, context))
		manager.register_ui("appearance", "hud.menu.appearance", func(_context): return {"title": "LOOK", "open": open_panel})
	return true


## The choices for one creation page, or null when no switched-on part offers any.
func _creation_page(page: String, context: Dictionary) -> Variant:
	if not options().any(func(option: Dictionary) -> bool: return Picker.page_of(option) == page):
		return null
	var choices := Picker.new(self, context.get("picked", {}), null, [page], false)
	choices.set_meta("page_title", CREATION_PAGES[page][1])
	return choices


func module_disable(_manager) -> bool:
	_reset()
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	if _world != null:
		_world.unlisten(CHANNEL)
		_world = null
	wardrobe.forget()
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
	if app.screen != ScreenIds.Screen.GAME:
		if not looks.is_empty():
			_reset()
		return
	if not looks.has("local"):
		_show("local", picked)
	if _world == null or not _world.is_online():
		_session = -1
	elif _session != _world.session:
		_session = _world.session
		_world.send(CHANNEL, {"op": "join", "look": picked})
	if not _waiting.is_empty():
		_dress(_waiting.pop_front())


func _world_provider():
	if world_override != null:
		return world_override
	if _app == null or _app.module_manager.get_state("world-network") != "enabled":
		return null
	return _app.module_manager.provider_of("world-network")


# --- parts ----------------------------------------------------------------------

func add_part(id: String, part: Object) -> void:
	parts[id] = part
	_changed_parts()


func remove_part(id: String) -> void:
	if not parts.has(id):
		return
	parts.erase(id)
	_changed_parts()


func _changed_parts() -> void:
	for key: String in looks:
		_show(key, looks[key])


## Everything there is to pick, the body first.
func options() -> Array:
	var list: Array = [{"key": "body", "title": "BODY", "page": "body", "choices": BODIES.keys().map(func(id): return [id, BODIES[id], null])}]
	for part: Object in parts.values():
		if part.has_method("option"):
			list.append(part.option())
	return list


# --- looks ----------------------------------------------------------------------

func _message(message: Dictionary) -> void:
	match str(message.get("op", "")):
		"looks":
			for entry: Variant in message.get("list", []) if message.get("list") is Array else []:
				if entry is Dictionary and entry.get("look") is Dictionary:
					_show(_key_of(entry), entry["look"])
		"look":
			if message.get("look") is Dictionary:
				_show(_key_of(message), message["look"])
		"gone":
			_forget(_key_of(message))


func _key_of(entry: Dictionary) -> String:
	var id := int(entry.get("id", -1))
	return "local" if _world != null and id == _world.my_id() else "p%d" % id


func _on_event(topic: String, payload: Dictionary) -> void:
	if topic == "actor.built" and KIND_LOOKS.has(payload.get("kind")):
		var dressed := str(payload["key"])
		if str(payload["path"]).begins_with("res://modules/appearance/bodies/"):
			models[dressed] = payload["model"]
			_wait(dressed)
		elif not looks.has(dressed):
			_show(dressed, KIND_LOOKS[payload["kind"]])
	elif topic == "actor.built" and payload.get("kind") == "player":
		var key := str(payload["key"])
		if str(payload["path"]).begins_with("res://modules/appearance/bodies/"):
			models[key] = payload["model"]
			_wait(key)
		elif _app != null and _app.screen == ScreenIds.Screen.GAME and not looks.has(key):
			_show(key, {})  # someone whose look has not arrived yet stands in the plain body
	elif topic == "appearance.dress":
		# Another module's stand-in (the profile showcase) wearing a look: its own, or, when that
		# is empty, the look of an actor already shown here ("like": "local" is your character).
		var look: Variant = payload.get("look")
		if str(payload.get("key", "")).is_empty():
			return
		if not (look is Dictionary and not look.is_empty()):
			look = looks.get(str(payload.get("like", "")), picked)
		_show(str(payload.get("key", "")), look if look is Dictionary else {})
	elif topic == "character.play":
		picked = payload.get("look", {}).duplicate() if payload.get("look") is Dictionary else {}


## Takes a look for an actor: the right body, then the parts, then a place in the dressing queue.
func _show(key: String, look: Dictionary) -> void:
	looks[key] = look
	publish("actor.body", {"key": key, "model": BODY_PATH % [body_of(look), 1]})
	for part: Object in parts.values():
		if part.has_method("shown"):
			part.shown(key, look)
	_wait(key)


func _forget(key: String) -> void:
	if not looks.has(key):
		return
	looks.erase(key)
	models.erase(key)
	_waiting.erase(key)
	for part: Object in parts.values():
		if part.has_method("shown"):
			part.shown(key, {})
	publish("actor.body", {"key": key, "model": ""})


func _wait(key: String) -> void:
	if not _waiting.has(key):
		_waiting.append(key)


func _reset() -> void:
	close_panel()
	_session = -1
	for key: String in looks.keys():
		_forget(key)


## Sends an event for the parent or one of its parts.
func publish(topic: String, payload: Dictionary) -> void:
	if _events != null:
		_events.publish(topic, payload)


static func body_of(look: Dictionary) -> String:
	var body := str(look.get("body", ""))
	return body if BODIES.has(body) else "male"


# --- drawing --------------------------------------------------------------------

func _dress(key: String) -> void:
	if looks.has(key) and is_instance_valid(models.get(key)):
		dress_model(models[key], looks[key], true)


## Dresses a body model in a look; `far` adds the lighter version for a distance.
func dress_model(model: Node3D, look: Dictionary, far: bool) -> void:
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var skeleton: Skeleton3D = found[0]
	var recipe := {"body": body_of(look), "swaps": {}, "hide": [], "pieces": []}
	for part: Object in parts.values():
		if part.has_method("dress"):
			part.dress(look, recipe)
	for detail: int in [1, 2] if far else [1]:
		var path := BODY_PATH % [recipe["body"], detail]
		var mesh := wardrobe.mesh_for(path, recipe)
		if mesh == null:
			return
		var shown: MeshInstance3D = skeleton.get_node_or_null("Look%d" % detail)
		if shown == null:
			shown = MeshInstance3D.new()
			shown.name = "Look%d" % detail
			shown.skin = wardrobe.skin_of(path)
			if far:
				shown.visibility_range_begin = 0.0 if detail == 1 else FAR_M
				shown.visibility_range_end = FAR_M if detail == 1 else 0.0
			skeleton.add_child(shown)
			shown.skeleton = NodePath("..")
		shown.mesh = mesh
	for child in skeleton.get_children():
		if child is MeshInstance3D and not str(child.name).begins_with("Look") and not child.has_meta("look_part"):
			child.hide()  # the body as it came in the file
	for part: Object in parts.values():
		if part.has_method("attach"):
			part.attach(model, look)


# --- changing it later ----------------------------------------------------------

## Opens MENU > LOOK (or closes it when it is open). True when it opened.
func open_panel() -> bool:
	if is_instance_valid(panel):
		close_panel()
		return false
	if _app == null or _app.screen != ScreenIds.Screen.GAME or not is_instance_valid(_app.game_screens.game_hud):
		return false
	var look = _app.game_style
	var hud: Control = _app.game_screens.game_hud
	var view: Vector2 = hud.get_viewport_rect().size
	var floor_y: float = HudLayout.bottom_top(view) - HudLayout.GAP
	var size := Vector2(minf(PANEL_SIZE.x, view.x - 24.0), minf(PANEL_SIZE.y, floor_y - 12.0))
	panel = PanelContainer.new()
	panel.name = "LookPanel"
	panel.position = Vector2(floorf((view.x - size.x) * 0.5), maxf(12.0, floorf((floor_y - size.y) * 0.5)))
	panel.custom_minimum_size = size
	panel.size = size
	panel.z_index = 45
	look.panel(panel, 16)
	hud.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var title := Label.new()
	title.text = "YOUR LOOK"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_font_override("font", look.title_font(4))
	look.label(title, "title", 4)
	column.add_child(title)
	var choice: Dictionary = looks.get("local", {}).duplicate(true)
	var picker := Picker.new(self, choice, look)
	picker.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(picker)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	for entry: Array in [["SAVE", func(): save(choice); close_panel()], ["CLOSE", close_panel]]:
		var button := Button.new()
		button.text = entry[0]
		button.custom_minimum_size = Vector2(160, 48)
		button.focus_mode = Control.FOCUS_NONE
		look.button(button)
		button.pressed.connect(entry[1])
		row.add_child(button)
	return true


func close_panel() -> void:
	if is_instance_valid(panel):
		panel.queue_free()
	panel = null


## Asks the server for the picked things in `choice`; the new look comes back like everyone's does.
func save(choice: Dictionary) -> void:
	var asked := {}
	for option: Dictionary in options():
		if choice.has(option["key"]):
			asked[option["key"]] = choice[option["key"]]
	if _world != null and _world.is_online():
		_world.send(CHANNEL, {"op": "choose", "look": asked})
