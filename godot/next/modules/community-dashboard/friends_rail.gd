extends VBoxContainer
## The community's right rail: find a player (name or 7-digit User ID), friend requests to accept
## or refuse, friends (in game and online first) each with a ⋯ menu, and then the panels other
## modules add through "hub.rail.*" slots (party, events, server, featured, highlights).
##
## A friend's ⋯ menu: View profile, Message, then the actions modules offer through
## "friend.action.*" slots ({username} -> [[label, Callable], ...]), such as INVITE TO PARTY.

## Panels in this order first; any other "hub.rail.*" panels follow, by name.
const RAIL_ORDER := ["hub.rail.party", "hub.rail.events", "hub.rail.status", "hub.rail.featured", "hub.rail.highlights"]
const STATE_ORDER := {"in_game": 0, "online": 1, "away": 2, "busy": 3}

var context: Dictionary
## The shell, for its label, button and colour helpers.
var shell
## Requests and friends: the only part that changes when the friend list reloads.
var _people := VBoxContainer.new()


func _ready() -> void:
	name = "FriendsColumn"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)
	_search()
	_people.name = "People"
	_people.add_theme_constant_override("separation", 12)
	add_child(_people)
	refresh_people()
	for slot: String in _rail_slots():
		var panel: Variant = context.ui_factory.call(slot, context)
		if panel is Control:
			add_child(HSeparator.new())
			add_child(panel)


## Redraws only the requests and friends (after the friend list or presence reloads); the search
## box and the modules' panels below stay as they are.
func refresh_people() -> void:
	for child in _people.get_children():
		child.queue_free()
	_requests()
	_friends()


func _search() -> void:
	var row := HBoxContainer.new()
	row.name = "PlayerSearch"
	add_child(row)
	var field := LineEdit.new()
	field.name = "PlayerSearchField"
	field.placeholder_text = "Find player"
	field.tooltip_text = "A player's name or 7-digit User ID"
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.max_length = 64
	if shell.iron != null:
		shell.iron.field(field)
	row.add_child(field)
	var go: Button = shell.button("", "FIND", false)
	go.name = "PlayerSearchGo"
	go.icon = load("res://modules/community-dashboard/assets/search.svg")
	go.custom_minimum_size = Vector2(36, 36)
	go.tooltip_text = "Open their profile"
	row.add_child(go)
	var find := func(_text := "") -> void:
		var wanted := field.text.strip_edges()
		if not wanted.is_empty() and context.get("open_profile") is Callable:
			context.open_profile.call(wanted)
	go.pressed.connect(find)
	field.text_submitted.connect(find)


func _requests() -> void:
	var incoming: Array = context.social.friend_requests.filter(func(r): return r is Dictionary and r.get("direction") == "incoming" and r.get("status", "pending") == "pending")
	if incoming.is_empty():
		return
	var title: Label = shell.label("REQUESTS  %d" % incoming.size(), 15, "highlight")
	title.name = "RequestsTitle"
	_people.add_child(title)
	for request: Dictionary in incoming:
		var row := HBoxContainer.new()
		row.name = "Request_" + str(request.get("from", ""))
		row.add_theme_constant_override("separation", 4)
		_people.add_child(row)
		var who := Button.new()
		who.text = str(request.get("from", ""))
		who.flat = true
		who.alignment = HORIZONTAL_ALIGNMENT_LEFT
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		who.add_theme_color_override("font_color", shell.token("text"))
		var from := str(request.get("from", ""))
		who.pressed.connect(func(): context.open_profile.call(from))
		row.add_child(who)
		for choice: Array in [["✓", true, "Accept"], ["✕", false, "Refuse"]]:
			var answer := Button.new()
			answer.name = "Accept" if choice[1] else "Refuse"
			answer.text = choice[0]
			answer.tooltip_text = choice[2]
			answer.custom_minimum_size = Vector2(32, 32)
			answer.focus_mode = Control.FOCUS_NONE
			if shell.iron != null:
				shell.iron.button(answer, true)
			var accept: bool = choice[1]
			answer.pressed.connect(func(): if context.get("respond_request") is Callable: context.respond_request.call(request, accept))
			row.add_child(answer)


func _friends() -> void:
	var friends: Array = context.social.friends.map(func(f): return str(f))
	friends.sort_custom(func(a, b):
		var rank_a: int = STATE_ORDER.get(str(context.social.get_presence(a).state), 4)
		var rank_b: int = STATE_ORDER.get(str(context.social.get_presence(b).state), 4)
		return rank_a < rank_b if rank_a != rank_b else a.naturalnocasecmp_to(b) < 0)
	var online_count := friends.filter(func(f): return str(context.social.get_presence(f).state) != "offline").size()
	var title: Label = shell.label("FRIENDS  %d / %d online" % [online_count, friends.size()] if not friends.is_empty() else "FRIENDS", 15, "highlight")
	title.name = "FriendsTitle"
	_people.add_child(title)
	if friends.is_empty():
		_people.add_child(shell.label("Add friends to\nstart connecting.", 12, "muted"))
	for friend: String in friends:
		_people.add_child(_friend_row(friend))


func _friend_row(friend: String) -> HBoxContainer:
	var state: Dictionary = context.social.get_presence(friend)
	var row := HBoxContainer.new()
	row.name = "Friend_" + friend
	row.add_theme_constant_override("separation", 6)
	var avatar_context: Dictionary = context.duplicate()
	avatar_context["avatar_username"] = friend
	var avatar: Variant = context.ui_factory.call("profile.avatar", avatar_context)
	if avatar is Control:
		avatar.custom_minimum_size = Vector2(32, 38)
		row.add_child(avatar)
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_theme_constant_override("separation", 0)
	row.add_child(who)
	var user: Button = shell.button(friend, "FRIEND", false)
	user.alignment = HORIZONTAL_ALIGNMENT_LEFT
	user.pressed.connect(func(): context.open_profile.call(friend))
	who.add_child(user)
	var status := str(state.state)
	var text := "● " + ("In game" if status == "in_game" else status.capitalize())
	if status == "in_game" and not str(state.get("game", "")).is_empty():
		text += " • " + str(state.game)
	var presence: Label = shell.label(text, 11, "muted" if status == "offline" else "highlight")
	presence.tooltip_text = context.social.presence_text(friend)
	presence.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	presence.custom_minimum_size.x = 90
	var colors := {"online": Color("#5fbf6a"), "away": Color("#e0b050"), "busy": Color("#ff5358"),
		"in_game": shell.iron.ACCENT if shell.iron != null else Color("#55B5E9")}
	if colors.has(status):
		presence.add_theme_color_override("font_color", colors[status])
	who.add_child(presence)
	row.add_child(_menu(friend))
	return row


## The ⋯ menu: View profile, Message, and every action modules offer for this friend.
func _menu(friend: String) -> MenuButton:
	var menu := MenuButton.new()
	menu.name = "FriendMenu"
	menu.text = "⋯"
	menu.tooltip_text = "Actions"
	menu.flat = true
	menu.custom_minimum_size = Vector2(28, 28)
	menu.add_theme_color_override("font_color", shell.token("highlight"))
	var actions: Array = [["View profile", func(): context.open_profile.call(friend)]]
	if context.get("message_friend") is Callable:
		actions.append(["Message", func(): context.message_friend.call(friend)])
	var asked: Dictionary = context.duplicate()
	asked["username"] = friend
	for slot: String in _slots("friend.action."):
		var offered: Variant = context.ui_factory.call(slot, asked)
		if offered is Array:
			for action: Variant in offered:
				if action is Array and action.size() == 2 and action[1] is Callable:
					actions.append([str(action[0]), action[1]])
	var popup := menu.get_popup()
	for index in actions.size():
		popup.add_item(actions[index][0], index)
	popup.id_pressed.connect(func(id: int): actions[id][1].call())
	menu.set_meta("actions", actions.map(func(a): return a[0]))
	return menu


func _rail_slots() -> Array:
	var found := _slots("hub.rail.")
	var ordered: Array = RAIL_ORDER.filter(func(slot): return slot in found)
	for slot: String in found:
		if slot not in ordered:
			ordered.append(slot)
	return ordered


func _slots(prefix: String) -> Array:
	var slots: Variant = context.get("ui_slots")
	return slots.call(prefix) if slots is Callable else []
