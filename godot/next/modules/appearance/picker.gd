extends HBoxContainer
## The look picker: the figure on the left, turning slowly, and a row of choices for everything that
## can be picked. What is picked is written into the dictionary it was given.
## `pages` keeps only the choices for those pages (an option's "page", "body" when it has none), so
## character creation can spread them over its pages; [] leaves only the figure, for its preview,
## and `figure` false leaves only the choices. The figure follows `picked` whoever changes it.

const TURN_SPEED := 0.5
const FIGURE_SIZE := Vector2i(220, 300)
const SWATCH := Vector2(40, 40)

var picked: Dictionary
var figure: Node3D
var _parent
var _style
var _stage: Node3D
var _body := ""
var _seen := 0


## `style` is the in-game look, when the picker is shown in game.
func _init(parent, choice: Dictionary, style = null, pages = null, with_figure := true) -> void:
	_parent = parent
	picked = choice
	_style = style
	name = "LookPicker"
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 16)
	if with_figure:
		add_child(_build_stage())
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 6)
	for option: Dictionary in parent.options():
		if pages == null or (pages as Array).has(page_of(option)):
			_add_option(column, option)
	if column.get_child_count() > 0:
		add_child(column)
	else:
		column.free()
	if with_figure:
		_redraw()


## Which page of character creation an option belongs on.
static func page_of(option: Dictionary) -> String:
	return str(option.get("page", "body"))


func _process(delta: float) -> void:
	if _stage == null:
		return
	if picked.hash() != _seen:
		_redraw()
	if is_instance_valid(figure):
		figure.rotation.y += TURN_SPEED * delta


func _add_option(column: VBoxContainer, option: Dictionary) -> void:
	var title := Label.new()
	title.text = str(option["title"])
	title.add_theme_font_size_override("font_size", 13)
	column.add_child(title)
	if _style != null:
		_style.label(title, "text")
	var row := HFlowContainer.new()
	row.name = "Pick_" + str(option["key"])
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	column.add_child(row)
	var group := ButtonGroup.new()
	for choice: Array in option["choices"]:
		var button := Button.new()
		button.name = str(choice[0])
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.button_pressed = choice[0] == picked.get(option["key"], option.get("default", option["choices"][0][0]))
		if choice[2] is Color:
			button.tooltip_text = str(choice[1])
			button.custom_minimum_size = SWATCH
			button.set_meta("style", "keep")  # the screen's own button style would cover the colour
			for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
				button.add_theme_stylebox_override(state, _swatch(choice[2], state.contains("pressed")))
		else:
			button.text = str(choice[1])
			button.custom_minimum_size = Vector2(110, 44)
			if _style != null:
				_style.button(button)
		button.pressed.connect(func():
			picked[option["key"]] = choice[0]
			if _stage != null:
				_redraw())
		row.add_child(button)


static func _swatch(color: Color, chosen: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(6)
	box.set_border_width_all(4 if chosen else 1)
	box.border_color = Color("#ffe2a0") if chosen else Color(0, 0, 0, 0.6)
	return box


## A small 3D scene of its own, so nothing of the world shows behind the figure.
func _build_stage() -> SubViewportContainer:
	var frame := SubViewportContainer.new()
	frame.custom_minimum_size = FIGURE_SIZE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var view := SubViewport.new()
	view.size = FIGURE_SIZE
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	frame.add_child(view)
	_stage = Node3D.new()
	view.add_child(_stage)
	var camera := Camera3D.new()
	camera.fov = 32
	camera.position = Vector3(0, 1.05, 3.75)
	camera.rotation.x = -0.03
	_stage.add_child(camera)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color("#c9d4ff")
	air.environment.ambient_light_energy = 0.55
	_stage.add_child(air)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	sun.light_energy = 0.9
	_stage.add_child(sun)
	return frame


## Stands the figure up in what is picked; a different body is a different model.
func _redraw() -> void:
	_seen = picked.hash()
	var body: String = _parent.body_of(picked)
	if body != _body:
		var turned := 0.0
		if is_instance_valid(figure):
			turned = figure.rotation.y
			figure.free()
		var path: String = _parent.BODY_PATH % [body, 1]
		if not ResourceLoader.exists(path):
			return
		figure = load(path).instantiate()
		_stage.add_child(figure)
		figure.rotation.y = turned
		_body = body
		var motion: AnimationPlayer = figure.get_node_or_null("AnimationPlayer")
		if motion != null and motion.has_animation("Idle"):
			motion.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
			motion.play("Idle")
	if is_instance_valid(figure):
		_parent.dress_model(figure, picked, false)
