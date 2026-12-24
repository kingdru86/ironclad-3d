extends RefCounted
## Client side of friend presence. While signed in it tells the server this player
## is online (or away / busy / invisible) every so often and asks which friends are, and what
## they are playing. The "social.presence_picker" slot lets the player choose their status
## (kept on this device). Without this module, or without the server module, friends simply
## show as offline.

const HEARTBEAT_SECONDS := 45.0
const STATES := ["online", "away", "busy", "invisible"]
const STATE_NAMES := {"online": "Online", "away": "Away", "busy": "Busy", "invisible": "Invisible"}
const STATE_COLORS := {"online": Color("#5fbf6a"), "away": Color("#e0b050"), "busy": Color("#ff5358"), "invisible": Color("#8a8a8a")}
const SAVE_PATH := "user://presence.cfg"

var state := "online"
var _elapsed := HEARTBEAT_SECONDS
var _transport = null


func module_enable(manager) -> bool:
	_elapsed = HEARTBEAT_SECONDS
	var saved := ConfigFile.new()
	if saved.load(SAVE_PATH) == OK and str(saved.get_value("presence", "state", "online")) in STATES:
		state = str(saved.get_value("presence", "state", "online"))
	if manager != null and manager.has_method("register_ui"):
		manager.register_ui("presence", "social.presence_picker", build_picker)
		manager.register_ui("presence", "account.status", func(_context): return {"states": STATES, "current": state, "set": set_state})
	return true


func module_disable(_manager) -> bool:
	_transport = null
	return true


## Chooses what friends see. Takes effect with the next heartbeat.
func set_state(value: String) -> bool:
	if value not in STATES:
		return false
	state = value
	_elapsed = HEARTBEAT_SECONDS
	var saved := ConfigFile.new()
	saved.set_value("presence", "state", value)
	saved.save(SAVE_PATH)
	return true


## The status picker: Online, Away, Busy or Invisible, with a coloured dot.
func build_picker(context: Dictionary) -> OptionButton:
	var picker := OptionButton.new()
	picker.name = "PresencePicker"
	picker.focus_mode = Control.FOCUS_NONE
	picker.tooltip_text = "What your friends see"
	for value: String in STATES:
		picker.add_item("● " + STATE_NAMES[value])
	picker.selected = STATES.find(state)
	var paint := func() -> void:
		picker.add_theme_color_override("font_color", STATE_COLORS[state])
		picker.add_theme_color_override("font_hover_color", STATE_COLORS[state])
	var style = context.get("style")
	if style != null and style.has_method("button"):
		style.button(picker, true)
	paint.call()
	picker.item_selected.connect(func(index: int) -> void:
		set_state(STATES[index])
		paint.call())
	return picker


## Called every frame by the app while signed in; `transport` is the remote auth service.
func tick(delta: float, transport) -> void:
	if transport == null or transport.session_token.is_empty():
		_elapsed = HEARTBEAT_SECONDS
		return
	_elapsed += delta
	if _elapsed < HEARTBEAT_SECONDS:
		return
	_elapsed = 0.0
	transport.send_presence(state)
	transport.list_presence()


## Turns the server's reply into the social service's presence table. A friend in the world is
## "in_game" (with "Character (World)" when they let friends see it); otherwise their own status.
static func apply(reply: Dictionary, social) -> void:
	for friend in social.friends:
		social.presence[friend] = {"state": "offline", "game": ""}
	var entries: Variant = reply.get("friends", [])
	if not entries is Array:
		return
	for entry: Variant in entries:
		if not entry is Dictionary or str(entry.get("username", "")) not in social.friends:
			continue
		var status := str(entry.get("state", "online"))
		var shown := {"state": status if status in ["online", "away", "busy"] else "online", "game": ""}
		if entry.get("in_game", false) == true:
			shown["state"] = "in_game"
			var playing: Variant = entry.get("playing")
			if playing is Dictionary:
				shown["game"] = "%s (%s)" % [str(playing.get("character", "")), str(playing.get("world", ""))]
		social.presence[str(entry.username)] = shown
