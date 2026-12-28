extends VBoxContainer
## The grid of avatar pictures a player picks from, with a status line.
var provider
var choices:Array[Button]=[]
var feedback:Label
var compact:=false
func _ready():
	var heading=Label.new()
	heading.text="Choose your portrait"
	add_child(heading)
	var grid=GridContainer.new()
	grid.columns=1 if compact else 2
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",6)
	add_child(grid)
	for entry in provider.catalog:
		var button=Button.new()
		button.text=str(entry.label).replace(" · ","\n")
		button.tooltip_text=entry.label
		button.toggle_mode=true
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button.custom_minimum_size=Vector2(100,110)
		button.expand_icon=true
		button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP
		button.add_theme_constant_override("icon_max_width",72)
		var path="res://modules/profile-avatars/assets/"+entry.id+".png"
		if ResourceLoader.exists(path): button.icon=load(path)
		button.set_meta("avatar_id",entry.id); button.pressed.connect(func(): provider.select_avatar(entry.id)); grid.add_child(button); choices.append(button)
	feedback=Label.new()
	feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	add_child(feedback)
	provider.changed.connect(_refresh)
	_refresh()
func _refresh():
	feedback.text=provider.message
	for choice in choices: choice.set_pressed_no_signal(choice.get_meta("avatar_id")==provider.choices.get(provider.viewer,"neutral-wanderer"))
func _exit_tree():
	if provider.changed.is_connected(_refresh): provider.changed.disconnect(_refresh)
