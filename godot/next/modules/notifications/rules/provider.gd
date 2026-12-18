extends RefCounted
## Notifications part "rules": what happens per kind of notification.
##   - The "Tell me about" switches under the list: Friends, Messages, Comments, Reactions.
##     Switching one off saves its kinds as muted; the server then stops creating them. Muted
##     kinds without a switch (for example ones another module adds) are kept as they are.
##   - Where an entry goes when chosen: "friends" opens the friends page, "chat:<name>" the
##     pop-out chat (or the built-in Messages page when the messenger is off), "post:<id>" home.
## Without this part there are no switches, and choosing an entry only marks it read.

const NotificationsHub = preload("res://modules/notifications/provider.gd")
const ID := "notifications-rules"
## What each switch turns on or off: the kinds of notification it covers.
const SETTING_KINDS := {"Friends": ["friend_request", "friend_accept"], "Messages": ["message"], "Comments": ["comment"], "Reactions": ["reaction"]}

## The switch buttons by title, while a list is built.
var checks: Dictionary = {}
var _hub


## Joins notifications. Does nothing when the notifications module is off.
func module_enable(_manager) -> bool:
	_hub = NotificationsHub.hub()
	if _hub != null:
		_hub.register(ID, self)
	return true


## Leaves notifications. Lists built from now on have no switches.
func module_disable(_manager) -> bool:
	if _hub != null:
		_hub.unregister(ID)
		if _hub.changed.is_connected(_show_muted):
			_hub.changed.disconnect(_show_muted)
	_hub = null
	checks.clear()
	return true


## Adds the heading and one switch per entry of SETTING_KINDS to the list's settings area.
func notifications_settings(container: Control, hub) -> void:
	var bell = container.get_parent()
	while bell != null and not bell.has_method("px"):
		bell = bell.get_parent()
	var px := func(size: float) -> int: return bell.px(size) if bell != null else int(size)
	var heading := Label.new()
	heading.text = "Tell me about (tap to switch off or on):"
	heading.add_theme_font_size_override("font_size", px.call(11))
	heading.add_theme_color_override("font_color", hub.app.appearance.token("muted"))
	container.add_child(heading)
	var row := HBoxContainer.new()
	container.add_child(row)
	checks.clear()
	for title in SETTING_KINDS:
		var check := Button.new()
		check.toggle_mode = true
		check.add_theme_font_size_override("font_size", px.call(10))
		check.toggled.connect(func(on: bool):
			_label_switch(check, title, on)
			_save(hub)
		)
		row.add_child(check)
		checks[title] = check
	if not hub.changed.is_connected(_show_muted):
		hub.changed.connect(_show_muted)
	_show_muted()


## Goes where the entry points. Returns false for a target it does not know.
func notifications_open_entry(item: Dictionary, hub) -> bool:
	var app = hub.app
	var target := str(item.get("target", ""))
	if target == "friends":
		app.show_friends()
	elif target.begins_with("chat:"):
		_open_chat(app, target.trim_prefix("chat:"))
	elif target.begins_with("post:"):
		app.show_home()
	else:
		return false
	return true


## Opens the pop-out chat when the messenger is on, otherwise the built-in messages page.
func _open_chat(app, friend: String) -> void:
	if app.messenger_active() and app.messenger_desktop != null:
		app.messenger_desktop.open_chat(friend)
	else:
		app.show_messages_to(friend)


## Sets each switch from the muted kinds in the store, without saving.
func _show_muted() -> void:
	if _hub == null:
		return
	for title in checks:
		var check: Button = checks[title]
		if not is_instance_valid(check):
			continue
		var on := true
		for kind in SETTING_KINDS[title]:
			on = on and kind not in _hub.muted
		check.set_pressed_no_signal(on)
		_label_switch(check, title, on)


## Writes "✓ Friends" or "✗ Friends" on a switch, so its state is clear without colour.
func _label_switch(button: Button, title: String, on: bool) -> void:
	button.text = ("✓ " if on else "✗ ") + title


## Sends the switches as the list of muted kinds, keeping muted kinds that have no switch.
func _save(hub) -> void:
	var covered: Array = []
	var muted: Array = []
	for title in SETTING_KINDS:
		for kind in SETTING_KINDS[title]:
			covered.append(kind)
			if is_instance_valid(checks.get(title)) and not checks[title].button_pressed:
				muted.append(kind)
	for kind in hub.muted:
		if kind not in covered and kind not in muted:
			muted.append(kind)
	hub.set_muted(muted)
