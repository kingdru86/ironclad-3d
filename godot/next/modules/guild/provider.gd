extends RefCounted
## Guilds (client), a parent module: the Guild panel, opened from SOCIAL > GUILD.
## The GUILD tab shows your guild (notice, roster with who is online, rank buttons for leaders and
## officers, invites) or, without one, your invites and a form to found a guild.
##
## It talks to the server's "guild" channel and passes everything on through the event bus, so
## parts never touch the network:
##   guild.message {...}         every message from the server (parts pick their own ops)
##   guild.send {"message": {}}  a part asks for a message to be sent to the server
## Parts add a tab through the UI slot "guild.tab.<id>", which returns
## {"title": String, "fill": Callable(body: VBoxContainer, look)}.
## It adds SOCIAL > GUILD through the core's "hud.social.guild" slot. Switched off, it is gone.

const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const HudLayout := preload("res://scripts/screens/hud_layout.gd")
const CHANNEL := "guild"
const PANEL_SIZE := Vector2(600, 580)
const RANK_NAMES := {"leader": "Leader", "officer": "Officer", "member": "Member"}
## What a refusal from the server means, for the panel's status line.
const REASONS := {
	"busy": "One moment.",
	"op": "That is not available.",
	"name": "Guild names are 3 to 20 letters, digits and spaces.",
	"taken": "That guild name is taken.",
	"full": "No more guilds can be founded right now.",
	"in_guild": "That character is already in a guild.",
	"no_guild": "You are not in a guild.",
	"rank": "Your rank cannot do that.",
	"guild_full": "The guild is full.",
	"offline": "Nobody of that name is online.",
	"version": "Guilds only take characters of their own version (Eternal, Seasonal or Blitz).",
	"invited": "They already have an invite from your guild.",
	"invites_full": "They have too many invites waiting.",
	"no_invite": "That invite is gone.",
	"gone": "That guild no longer exists.",
	"leader_leave": "Hand the guild to another member first, or disband it.",
	"no_member": "No member has that name.",
	"text": "That text cannot be used.",
	"unavailable": "Guilds are not available right now.",
}

## The last view from the server: {"guild": null|{...}, "rank", "invites", "max"}.
var state: Dictionary = {}
var panel: PanelContainer
var tab := "guild"
var world_override = null
var _manager
var _events
var _app
var _world
var _session := -1
var _body: VBoxContainer
var _status: Label
var _tabs: HBoxContainer


func module_enable(manager) -> bool:
	_manager = manager
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
		manager.register_ui("guild", "hud.social.guild", func(_context): return {"title": "GUILD", "open": open_panel})
	return true


func module_disable(_manager_arg) -> bool:
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	close_panel()
	if _world != null:
		_world.unlisten(CHANNEL)
		_world = null
	_session = -1
	state = {}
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
		_session = -1
		close_panel()
		return
	if _session != _world.session:
		_session = _world.session
		_world.send(CHANNEL, {"op": "join"})


func _world_provider():
	if world_override != null:
		return world_override
	if _app == null or _app.module_manager.get_state("world-network") != "enabled":
		return null
	return _app.module_manager.modules.get("world-network", {}).get("provider")


func _message(message: Dictionary) -> void:
	match str(message.get("op", "")):
		"guild":
			state = message.duplicate(true)
			if tab == "guild":
				_fill_guild()
		"invited":
			say("%s invited you to %s." % [str(message.get("from", "")), str(message.get("name", "a guild"))])
			if _events != null:
				_events.publish("chat.line", {"channel": "Guild", "text": "%s invited you to the guild %s. Open SOCIAL > GUILD to answer." % [
					str(message.get("from", "")), str(message.get("name", ""))]})
		"denied":
			say(str(REASONS.get(str(message.get("reason", "")), "Refused.")))
	if _events != null:
		_events.publish("guild.message", message.duplicate(true))


func _on_event(topic: String, payload: Dictionary) -> void:
	if topic == "guild.send" and payload.get("message") is Dictionary:
		send(payload["message"])


## Sends a message to the server's guild channel. False while not in the world.
func send(message: Dictionary) -> bool:
	if _world == null or not _world.is_online():
		return false
	return _world.send(CHANNEL, message)


## The guild you are in ({} without one).
func my_guild() -> Dictionary:
	return state["guild"] if state.get("guild") is Dictionary else {}


# --- the panel ------------------------------------------------------------------

## Opens the Guild panel (or closes it when it is open). True when it opened.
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
	panel.name = "GuildPanel"
	panel.position = Vector2(floorf((view.x - size.x) * 0.5), maxf(12.0, floorf((floor_y - size.y) * 0.5)))
	panel.custom_minimum_size = size
	panel.size = size
	panel.z_index = 45
	look.window(panel, 18)
	hud.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var title := Label.new()
	title.text = "GUILD"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_font_override("font", look.title_font(4))
	look.label(title, "title", 4)
	column.add_child(title)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 8)
	_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_body = VBoxContainer.new()
	_body.name = "Body"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	look.label(_status, "accent")
	column.add_child(_status)
	column.add_child(_button("CLOSE", close_panel, look, Vector2(160, 48)))
	column.get_child(column.get_child_count() - 1).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	send({"op": "view"})
	select(tab if tab == "guild" or _manager.has_ui("guild.tab." + tab) else "guild")
	return true


func close_panel() -> void:
	if is_instance_valid(panel):
		panel.queue_free()
	panel = null
	_body = null


## Shows tab `id`: "guild" (this module's own) or a part's tab.
func select(id: String) -> void:
	if not is_instance_valid(panel):
		return
	tab = id
	say("")
	_build_tabs()
	_clear()
	if id == "guild":
		_fill_guild()
		return
	var entry: Variant = _manager.build_ui("guild.tab." + id, {}) if _manager != null else null
	if entry is Dictionary and entry.get("fill") is Callable:
		entry["fill"].call(_body, _app.game_style)


## A short line under the panel's content (refusals, invites).
func say(text: String) -> void:
	if is_instance_valid(_status):
		_status.text = text


func _build_tabs() -> void:
	for child in _tabs.get_children():
		child.queue_free()
	var entries := [["guild", "GUILD"]]
	for slot: String in (_manager.ui_slots("guild.tab.") if _manager != null else []):
		var entry: Variant = _manager.build_ui(slot, {})
		if entry is Dictionary and not str(entry.get("title", "")).is_empty():
			entries.append([slot.trim_prefix("guild.tab."), str(entry["title"]).left(14)])
	for pair: Array in entries:
		var button := Button.new()
		button.name = "Tab_" + pair[0]
		button.text = pair[1]
		button.custom_minimum_size = Vector2(130, 44)
		button.focus_mode = Control.FOCUS_NONE
		_app.game_style.tab(button, pair[0] == tab)
		button.pressed.connect(select.bind(pair[0]))
		_tabs.add_child(button)


func _clear() -> void:
	if not is_instance_valid(_body):
		return
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()


## Rebuilds the GUILD tab from the last view.
func _fill_guild() -> void:
	if not is_instance_valid(_body) or tab != "guild":
		return
	_clear()
	var look = _app.game_style
	if state.is_empty():
		_line("Loading…", "muted", look)
		return
	var guild := my_guild()
	if guild.is_empty():
		_fill_no_guild(look)
	else:
		_fill_member(guild, look)


func _fill_no_guild(look) -> void:
	_line("You are not in a guild.", "text", look)
	_invites(look)
	_line("Found a guild (you become its leader):", "muted", look)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_body.add_child(row)
	var field := _field("Guild name", look, 20)
	row.add_child(field)
	row.add_child(_button("FOUND", func(): send({"op": "create", "name": field.text}), look))


func _invites(look) -> void:
	var invites: Array = state.get("invites", []) if state.get("invites") is Array else []
	for invite: Variant in invites:
		if not invite is Dictionary:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_body.add_child(row)
		var text := Label.new()
		text.text = "%s invites you to %s" % [str(invite.get("from", "")), str(invite.get("name", ""))]
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		look.label(text, "title")
		row.add_child(text)
		var id := str(invite.get("guild", ""))
		row.add_child(_button("ACCEPT", func(): send({"op": "accept", "guild": id}), look, Vector2(110, 44)))
		row.add_child(_button("DECLINE", func(): send({"op": "decline", "guild": id}), look, Vector2(110, 44)))


func _fill_member(guild: Dictionary, look) -> void:
	var rank := str(state.get("rank", "member"))
	var members: Array = guild.get("members", []) if guild.get("members") is Array else []
	var heading := Label.new()
	heading.text = "%s   •   %s   •   %d / %d members" % [str(guild.get("name", "")), str(guild.get("world", "")),
		members.size(), int(state.get("max", 50))]
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	look.label(heading, "title")
	_body.add_child(heading)
	var notice := str(guild.get("notice", ""))
	if rank == "member":
		_line(notice if not notice.is_empty() else "No notice yet.", "text" if not notice.is_empty() else "muted", look)
	else:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_body.add_child(row)
		var field := _field("Guild notice", look, 120)
		field.text = notice
		row.add_child(field)
		row.add_child(_button("SAVE", func(): send({"op": "notice", "text": field.text}), look, Vector2(110, 44)))
	for entry: Variant in members:
		if entry is Dictionary:
			_member_row(entry, rank, look)
	if rank != "member":
		var invite := HBoxContainer.new()
		invite.add_theme_constant_override("separation", 8)
		_body.add_child(invite)
		var who := _field("Character name to invite", look, 24)
		invite.add_child(who)
		invite.add_child(_button("INVITE", func(): send({"op": "invite", "name": who.text}), look))
	_invites(look)
	var leave := _button("DISBAND GUILD" if rank == "leader" and members.size() <= 1 else "LEAVE GUILD",
		func(): send({"op": "leave"}), look, Vector2(240, 48))
	leave.add_theme_color_override("font_color", look.DANGER)
	leave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_body.add_child(leave)
	if rank == "leader" and members.size() > 1:
		var disband := _button("DISBAND GUILD", func(): send({"op": "disband"}), look, Vector2(240, 48))
		disband.add_theme_color_override("font_color", look.DANGER)
		disband.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_body.add_child(disband)


## One roster line: online dot, name, class, rank, and the buttons your rank allows on them.
func _member_row(entry: Dictionary, my_rank: String, look) -> void:
	var name := str(entry.get("name", ""))
	var theirs := str(entry.get("rank", "member"))
	var row := HBoxContainer.new()
	row.name = "Member_" + name
	row.add_theme_constant_override("separation", 6)
	_body.add_child(row)
	var text := Label.new()
	text.text = "%s %s   %s   %s" % ["●" if entry.get("online") == true else "○", name, str(entry.get("class", "")),
		RANK_NAMES.get(theirs, theirs)]
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	look.label(text, "good" if entry.get("online") == true else "muted")
	row.add_child(text)
	var me := str(_app.selected_character) if _app != null else ""
	if name == me:
		return
	if my_rank == "leader":
		if theirs == "member":
			row.add_child(_small("PROMOTE", func(): send({"op": "promote", "name": name}), look))
		elif theirs == "officer":
			row.add_child(_small("DEMOTE", func(): send({"op": "demote", "name": name}), look))
		row.add_child(_small("LEADER", func(): send({"op": "transfer", "name": name}), look))
	if my_rank == "leader" or (my_rank == "officer" and theirs == "member"):
		var kick := _small("REMOVE", func(): send({"op": "kick", "name": name}), look)
		kick.add_theme_color_override("font_color", look.DANGER)
		row.add_child(kick)


func _line(text: String, kind: String, look) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	look.label(label, kind)
	_body.add_child(label)


func _field(hint: String, look, limit: int) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = hint
	field.max_length = limit
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.y = 44
	look.field(field)
	return field


func _button(text: String, action: Callable, look, size := Vector2(150, 48)) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = size
	button.focus_mode = Control.FOCUS_NONE
	look.button(button)
	button.pressed.connect(action)
	return button


func _small(text: String, action: Callable, look) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 36)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 12)
	look.button(button, true)
	button.pressed.connect(action)
	return button
