extends CanvasLayer
## The Character Showcase window: a turning 3D preview of the player's character with what it
## wears, beside its details and its equipment list (rarity colours). The preview has its own
## small world and renders only while this window is open; closing it frees everything.
##
## The model comes through the shared "actor_visuals" contract (the actor-motion module dresses
## any anchor in that group); the held weapon comes from the items module's "items.held_model"
## UI slot. Without those modules the preview shows a plain figure and no weapon.

const SLOT_NAMES := {"head": "Head", "chassis": "Chest", "shoulders": "Shoulders", "arms": "Arms", "hands": "Hands",
	"legs": "Legs", "drive": "Boots", "offhand": "Off-hand", "module": "Amulet", "weapon": "Weapon"}
const TURN_SPEED := 0.5

var provider
var username := ""
var style
var _figure: Node3D
var _viewport: SubViewport


func _ready() -> void:
	layer = 96
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(event): if event is InputEventMouseButton and event.pressed: provider.close_showcase())
	add_child(shade)
	var window := PanelContainer.new()
	window.name = "ShowcaseWindow"
	window.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	window.custom_minimum_size = Vector2(640, 430)
	window.position -= window.custom_minimum_size * 0.5
	if style != null:
		style.window(window, 18)
	add_child(window)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	window.add_child(columns)
	var stage := SubViewportContainer.new()
	stage.name = "Stage"
	stage.stretch = true
	stage.custom_minimum_size = Vector2(280, 380)
	columns.add_child(stage)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	stage.add_child(_viewport)
	_build_stage()
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 6)
	columns.add_child(side)
	var view: Dictionary = provider.view_of(username)
	var character: Dictionary = view.get("character", {}) if view.get("character") is Dictionary else {}
	side.add_child(_label("CHARACTER SHOWCASE", 18, "title"))
	side.add_child(_label(str(character.get("name", username)), 22, "accent"))
	if not str(view.get("title", "")).is_empty():
		side.add_child(_label(str(view["title"]), 13, "muted"))
	side.add_child(_label(provider.character_line(view), 13, "text"))
	if view.get("guild") is Dictionary:
		side.add_child(_label("%s  •  %s" % [str(view["guild"].get("name", "")), str(view["guild"].get("rank", "")).capitalize()], 13, "text"))
	side.add_child(HSeparator.new())
	side.add_child(_label("EQUIPPED", 14, "title"))
	var worn: Array = view.get("worn", []) if view.get("worn") is Array else []
	if worn.is_empty():
		side.add_child(_label("Nothing equipped." if view.has("worn") else "Equipment is hidden.", 12, "muted"))
	for item: Variant in worn:
		if item is Dictionary:
			var line := _label("%s  %s" % [SLOT_NAMES.get(str(item.get("slot", "")), str(item.get("slot", ""))), str(item.get("name", ""))], 13, "text")
			var color := Color.from_string(str(item.get("color", "")), Color.WHITE)
			line.add_theme_color_override("font_color", color)
			side.add_child(line)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(spacer)
	var close := Button.new()
	close.name = "CloseShowcase"
	close.text = "CLOSE"
	close.custom_minimum_size = Vector2(160, 46)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if style != null:
		style.button(close)
	close.pressed.connect(provider.close_showcase)
	side.add_child(close)


## The little world: light, camera and the figure (an anchor the actor module dresses).
func _build_stage() -> void:
	var world := Node3D.new()
	_viewport.add_child(world)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.75, 0.72, 0.68)
	environment.environment.ambient_light_energy = 0.7
	world.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 35, 0)
	sun.light_color = Color("#ffe6c0")
	world.add_child(sun)
	var camera := Camera3D.new()
	camera.fov = 34.0
	world.add_child(camera)
	camera.look_at_from_position(Vector3(0, 1.15, 3.4), Vector3(0, 0.95, 0))
	_figure = Node3D.new()
	_figure.name = "ShowcaseFigure"
	_figure.set_meta("actor_kind", "player")
	_figure.set_meta("actor_key", "showcase")
	_figure.add_to_group("actor_visuals")
	var stand_in := MeshInstance3D.new()
	var body := CapsuleMesh.new()
	body.radius = 0.32
	body.height = 1.8
	stand_in.mesh = body
	stand_in.position.y = 0.9
	_figure.add_child(stand_in)
	world.add_child(_figure)
	var held: Variant = provider.held_model_for(username)
	var bus = provider.event_bus
	if bus != null:
		# Dressed as the character really looks (body, hair, gear): the look their profile
		# shares, or for your own character the one you are playing in.
		var own: bool = username.is_empty() or username == provider.viewer
		var look: Variant = provider.view_of(username).get("look", {})
		bus.publish("appearance.dress", {"key": "showcase", "look": look if look is Dictionary else {}, "like": "local" if own else ""})
		# A look that carries its weapons is held by appearance; otherwise hold the worn one here.
		if not (look is Dictionary and look.has("hold")):
			bus.publish("actor.hold", {"key": "showcase", "model": str(held) if held is String else ""})


func _process(delta: float) -> void:
	if is_instance_valid(_figure):
		_figure.rotation.y += TURN_SPEED * delta


func _label(text: String, font_size: int, kind: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	if style != null:
		style.label(label, kind, 2)
	return label
