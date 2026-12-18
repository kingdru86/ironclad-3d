extends "res://modules/messenger/messenger_window.gd"
## The main messenger window: the frame every part adds to.
## The frame itself has the menu bar (Messenger and Help menus), your name with the
## Online / Away / Invisible choice, the toolbar's Profile button and a status line.
## Parts add tabs, toolbar buttons, menus and View switches while the window is built
## (hook `messenger_buddy`); it then lays them out in a fixed order. It only draws what the app
## already knows; every action goes back through `desktop` or the part that added it.

const NO_PARTS_TEXT := "No messenger parts are switched on."

var desktop
var app
var status_line: Label
var name_label: Label
var status_choice: OptionButton
## The tab buttons, in the order the tabs were added.
var tab_buttons: Array[Button] = []
var _tabs: Array = []  ## [{id, title, content, on_show}]
var _tools: Array = []  ## [icon, caption, action]
var _menus: Array = []  ## [title, items, handler]
var _switches: Array = []  ## [text, checked, changed]
var _refreshers: Array[Callable] = []
var _tab := -1


## Lets the parts add their pieces, then builds the menu bar, profile header, tabs, toolbar and
## the tabs' contents.
func build(owner_desktop, owner_app) -> void:
	desktop = owner_desktop
	app = owner_app
	set_heading("IRONCLAD MESSENGER")
	for part in desktop.parts_with("messenger_buddy"):
		part.messenger_buddy(self, desktop)
	body.add_child(_menu_bar())
	body.add_child(_profile_header())
	if not _tabs.is_empty():
		body.add_child(_tab_row())
	body.add_child(_toolbar())
	for tab in _tabs:
		tab.content.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(tab.content)
	if _tabs.is_empty():
		var empty: Label = style.label(NO_PARTS_TEXT, 12, true)
		empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(empty)
	status_line = style.label("", 12, true)
	body.add_child(status_line)
	if not _tabs.is_empty():
		_select(0)


## A part adds a tab. `content` fills the window while the tab is chosen; `on_show` runs each
## time the tab is chosen.
func add_tab(id: String, title: String, content: Control, on_show := Callable()) -> void:
	_tabs.append({"id": id, "title": title, "content": content, "on_show": on_show})


## A part adds a toolbar button with a caption underneath. They come before Profile.
func add_tool(icon: String, caption: String, action: Callable) -> void:
	_tools.append([icon, caption, action])


## A part adds a drop-down menu between View and Help; "-" is a separator.
## `handler` receives the chosen item's index.
func add_menu(title: String, items: Array, handler: Callable) -> void:
	_menus.append([title, items, handler])


## A part adds an on/off switch to the View menu. `changed` receives the new value.
func add_view_switch(text: String, checked: bool, changed: Callable) -> void:
	_switches.append([text, checked, changed])


## A part asks to redraw its tab whenever the buddy list is refreshed.
func on_refresh(redraw: Callable) -> void:
	_refreshers.append(redraw)


## Shows the tab a part added under `id`. Does nothing when there is no such tab.
func show_tab(id: String) -> void:
	for index in _tabs.size():
		if _tabs[index].id == id:
			_select(index)


## Shows one line of status text at the bottom of the window.
func notify(text: String) -> void:
	status_line.text = text


## Redraws your name and every part's tab from the latest data.
func refresh() -> void:
	name_label.text = _my_name()
	for redraw in _refreshers:
		redraw.call()


## The signed-in player's account name.
func _my_name() -> String:
	return str(app.remote_auth.account.get("username", "You"))


## The Messenger, View, the parts' and Help menus. View is left out when no part added a switch.
func _menu_bar() -> HBoxContainer:
	var bar := HBoxContainer.new()
	var messenger := _menu("Messenger", ["Online", "Away", "Invisible", "-", "Close messenger"])
	messenger.id_pressed.connect(func(id):
		if id < 3:
			desktop.set_status(["online", "away", "invisible"][id])
			status_choice.select(id)
		elif id == 4:
			close()
	)
	var popups: Array[PopupMenu] = [messenger]
	if not _switches.is_empty():
		var view := _menu("View", _switches.map(func(entry): return entry[0]))
		for index in _switches.size():
			view.set_item_as_checkable(index, true)
			view.set_item_checked(index, _switches[index][1])
		view.id_pressed.connect(func(id):
			view.toggle_item_checked(id)
			_switches[id][2].call(view.is_item_checked(id))
		)
		popups.append(view)
	for entry in _menus:
		var popup := _menu(entry[0], entry[1])
		popup.id_pressed.connect(entry[2])
		popups.append(popup)
	var help := _menu("Help", ["About Messenger"])
	help.id_pressed.connect(func(_id): notify("Double-click a friend to chat. Rooms are public."))
	popups.append(help)
	for popup in popups:
		bar.add_child(popup.get_parent())
	return bar


## One drop-down menu; the item "-" becomes a separator. Returns its popup.
func _menu(title: String, items: Array) -> PopupMenu:
	var button := MenuButton.new()
	button.text = title
	button.flat = true
	button.add_theme_font_size_override("font_size", style.px(12))
	button.add_theme_color_override("font_color", style.text_color())
	var popup := button.get_popup()
	for item in items:
		if item == "-":
			popup.add_separator()
		else:
			popup.add_item(item)
	return popup


## The player's initial in a circle, their name and the Online / Away / Invisible choice.
func _profile_header() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", style.card_style(8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", style.px(8))
	card.add_child(row)
	var badge := PanelContainer.new()
	var circle := StyleBoxFlat.new()
	circle.bg_color = style.appearance.accent()
	circle.set_corner_radius_all(style.px(22))
	badge.add_theme_stylebox_override("panel", circle)
	badge.custom_minimum_size = Vector2(style.px(44), style.px(44))
	var initial: Label = style.label(_my_name().left(1).to_upper(), 20)
	initial.add_theme_color_override("font_color", style.appearance.token("on_accent"))
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	initial.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	badge.add_child(initial)
	row.add_child(badge)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	name_label = style.label(_my_name(), 15)
	text.add_child(name_label)
	status_choice = OptionButton.new()
	for state in ["Online", "Away", "Invisible"]:
		status_choice.add_item(state)
	status_choice.item_selected.connect(func(index): desktop.set_status(["online", "away", "invisible"][index]))
	text.add_child(status_choice)
	return card


## One button per tab, side by side.
func _tab_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", style.px(2))
	for index in _tabs.size():
		var tab := Button.new()
		tab.text = _tabs[index].title
		tab.pressed.connect(_select.bind(index))
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_color_override("font_color", style.text_color())
		tab.add_theme_font_size_override("font_size", style.px(12))
		row.add_child(tab)
		tab_buttons.append(tab)
	return row


## The parts' quick buttons, then Profile (opens your profile page).
func _toolbar() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", style.px(10))
	for entry in _tools:
		row.add_child(_tool(entry[0], entry[1], entry[2]))
	row.add_child(_tool("◉", "Profile", func(): app.show_profile()))
	return row


## One toolbar button with its caption underneath.
func _tool(icon: String, caption: String, action: Callable) -> VBoxContainer:
	var column := VBoxContainer.new()
	var button := Button.new()
	button.text = icon
	button.flat = true
	button.custom_minimum_size = Vector2(style.px(40), style.px(32))
	button.add_theme_font_size_override("font_size", style.px(20))
	button.add_theme_color_override("font_color", style.highlight_color())
	button.pressed.connect(action)
	column.add_child(button)
	var label: Label = style.label(caption, 11, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(label)
	return column


## Shows one tab's content, highlights its button and runs its `on_show`.
func _select(index: int) -> void:
	_tab = index
	for other in _tabs.size():
		_tabs[other].content.visible = other == index
		tab_buttons[other].add_theme_stylebox_override("normal", style.tab_style(other == index))
	if _tabs[index].on_show.is_valid():
		_tabs[index].on_show.call()
