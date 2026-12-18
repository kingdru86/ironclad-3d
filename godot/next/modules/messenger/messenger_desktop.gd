extends CanvasLayer
## The pop-out messenger: a small launcher, the buddy list and the parts' windows (one per
## conversation or chat room). It floats above every screen, including the 3D world.
##
## It talks to the server only through the app's remote service, and only while the
## messenger module is on and a player is signed in. When that stops being true every
## window is closed. It runs the polling loop for all windows (the parts only poll what they
## opened) and skips a polling round whenever MAX_QUEUE requests are already waiting.
## What each tab, window and reply does belongs to a part; see provider.gd for the hooks.

const BuddyWindow = preload("res://modules/messenger/buddy_window.gd")
const MessengerStyle = preload("res://modules/messenger/messenger_style.gd")
const MessengerHub = preload("res://modules/messenger/provider.gd")

const LIST_SECONDS := 20.0
const MAX_QUEUE := 6
const LAUNCHER_TEXT := "✉  MESSENGER"

var app
var style
var launcher: Button
var buddy
var _list_timer := LIST_SECONDS
var _visible_check := 0.0
var _opened := 0
var _revision := -1


## Creates the launcher button and starts listening to server replies. Called once by the app.
func setup(owner_app) -> void:
	app = owner_app
	layer = 90
	style = MessengerStyle.new(app.appearance, _screen_zoom())
	launcher = Button.new()
	launcher.text = LAUNCHER_TEXT
	launcher.add_theme_font_size_override("font_size", style.px(12))
	launcher.add_theme_color_override("font_color", app.appearance.token("on_accent"))
	var box := StyleBoxFlat.new()
	box.bg_color = app.appearance.accent()
	box.set_corner_radius_all(style.px(16))
	box.set_content_margin_all(style.px(7))
	launcher.add_theme_stylebox_override("normal", box)
	launcher.add_theme_stylebox_override("hover", box)
	launcher.add_theme_stylebox_override("pressed", box)
	launcher.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	launcher.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	launcher.grow_vertical = Control.GROW_DIRECTION_BEGIN
	launcher.offset_right = -style.px(10)
	launcher.offset_bottom = -style.px(10)
	launcher.pressed.connect(toggle_buddy_list)
	launcher.visible = false
	add_child(launcher)
	app.remote_auth.completed.connect(_on_reply)


## True while the messenger module is on and a player is signed in.
func active() -> bool:
	return app.messenger_active()


## The enabled parts that have `method`, in a fixed order; empty when the messenger is off.
func parts_with(method: String) -> Array:
	var hub = MessengerHub.hub()
	return hub.with_hook(method) if hub != null else []


## The launcher button: creates the buddy list the first time, then shows or hides it.
func toggle_buddy_list() -> void:
	if buddy == null or not is_instance_valid(buddy):
		buddy = BuddyWindow.new()
		app.add_child(buddy)
		buddy.setup(style, "IRONCLAD MESSENGER", fit(Vector2i(320, 600)), Vector2i(style.px(10), style.px(60)))
		buddy.build(self, app)
		refresh_all()
		buddy.show()
	elif buddy.visible:
		buddy.hide()
	else:
		buddy.show()
		buddy.grab_focus()
		refresh_all()


## Sets the presence state ("online", "away" or "invisible") through the presence module.
## Does nothing when that module is off.
func set_status(state: String) -> void:
	var provider = app.module_manager.modules.get("presence", {}).get("provider")
	if provider != null and provider.has_method("set_state"):
		provider.set_state(state)


## Asks every part for fresh data and redraws the buddy list.
func refresh_all() -> void:
	for part in parts_with("messenger_refresh"):
		part.messenger_refresh(self)
	refresh_buddy()


## Redraws the buddy list, if it is open.
func refresh_buddy() -> void:
	if buddy != null and is_instance_valid(buddy):
		buddy.refresh()


## Opens (or brings forward) a private chat with `friend` through the part that offers chats.
## Returns false, and does nothing, when no such part is on.
func open_chat(friend: String) -> bool:
	for part in parts_with("messenger_open_chat"):
		if part.messenger_open_chat(friend, self):
			return true
	return false


## True when some part can open a private chat.
func can_open_chat() -> bool:
	return not parts_with("messenger_open_chat").is_empty()


## Sends a friend request to `name` through the part that offers friends. Returns false, and
## does nothing, when no such part is on.
func befriend(name: String) -> bool:
	for part in parts_with("messenger_befriend"):
		if part.messenger_befriend(name, self):
			return true
	return false


## True when some part can send friend requests.
func can_befriend() -> bool:
	return not parts_with("messenger_befriend").is_empty()


## Lets the parts add controls under a new private chat window.
func add_chat_tools(window) -> void:
	for part in parts_with("messenger_chat_tools"):
		part.messenger_chat_tools(window, self)


## Shows a line of status text in every open private chat window.
func notice_chats(text: String) -> void:
	for part in parts_with("messenger_chat_notice"):
		part.messenger_chat_notice(text, self)


## Shows one line of text at the bottom of the buddy list, if it is open.
func buddy_notice(text: String) -> void:
	if buddy != null and is_instance_valid(buddy):
		buddy.notify(text)


## Shows the total unread messages on the launcher; 0 shows the plain label.
func set_unread(total: int) -> void:
	launcher.text = LAUNCHER_TEXT + ("  (%d)" % total if total > 0 else "")


## Adds a part's window to the app and gives it a start position. Returns the window.
func add_window(window, wanted_pixels: Vector2i):
	app.add_child(window)
	window.setup(style, "", fit(wanted_pixels), next_position())
	return window


## Converts a size given in screen pixels into app units and limits it to the visible area
## (leaving room for the launcher and the edges).
func fit(wanted_pixels: Vector2i) -> Vector2i:
	var area := Vector2i(app.get_viewport().get_visible_rect().size)
	var wanted := Vector2i(style.px(wanted_pixels.x), style.px(wanted_pixels.y))
	return Vector2i(mini(wanted.x, area.x - style.px(16)), mini(wanted.y, area.y - style.px(110)))


## A start position that moves a little for each new window, so they do not sit exactly on top of each other.
func next_position() -> Vector2i:
	_opened += 1
	return Vector2i(style.px(30 + (_opened % 6) * 18), style.px(90 + (_opened % 6) * 18))


## Screen pixels to app units: the app's virtual space is shrunk onto small screens.
func _screen_zoom() -> float:
	var virtual_width: float = app.get_viewport().get_visible_rect().size.x
	return virtual_width / maxf(1.0, float(app.get_viewport().get_window().size.x))


## Every frame: shows or hides the launcher (twice a second), rebuilds the buddy list when a
## part came or went, and lets the parts send the polls that are due.
func _process(delta: float) -> void:
	_visible_check += delta
	if _visible_check >= 0.5:
		_visible_check = 0.0
		launcher.visible = active()
		if not active():
			_close_everything()
			return
		_rebuild_when_parts_change()
	if not active() or app.remote_auth.queued_requests.size() >= MAX_QUEUE:
		return
	_list_timer += delta
	if _list_timer >= LIST_SECONDS:
		_list_timer = 0.0
		refresh_all()
	for part in parts_with("messenger_poll"):
		part.messenger_poll(delta, self)


## A part was switched on or off: the open buddy list is built again so its tabs, tools and
## menus match the parts that are on. A hidden one is simply dropped and built on next open.
func _rebuild_when_parts_change() -> void:
	var hub = MessengerHub.hub()
	var revision: int = hub.revision if hub != null else -1
	if revision == _revision:
		return
	_revision = revision
	if buddy == null or not is_instance_valid(buddy):
		return
	var was_visible: bool = buddy.visible
	buddy.queue_free()
	buddy = null
	if was_visible:
		toggle_buddy_list()


## Frees every messenger window without telling the server (the session has ended).
func _close_everything() -> void:
	for part in parts_with("messenger_close"):
		part.messenger_close(self)
	if buddy != null and is_instance_valid(buddy):
		buddy.queue_free()
		buddy = null


## Every reply from the server passes through here and on to the parts.
func _on_reply(result: Dictionary) -> void:
	for part in parts_with("messenger_reply"):
		part.messenger_reply(result, self)


## The value when it is a dictionary, otherwise an empty one, so an unexpected reply cannot crash the UI.
static func dict_of(value) -> Dictionary:
	return value if typeof(value) == TYPE_DICTIONARY else {}


## The value when it is an array, otherwise an empty one.
static func array_of(value) -> Array:
	return value if typeof(value) == TYPE_ARRAY else []
