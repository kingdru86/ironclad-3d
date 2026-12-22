extends VBoxContainer
## The party list. In the community (PARTY panel): members with their character and world, ✕ to
## remove one (leader), LEAVE, "Open to friends" (leader) and invites to accept or decline.
## In the HUD (`compact`): just the members' characters, or "Solo expedition".

var provider
var style
var compact := false


func _ready() -> void:
	name = "PartyHud" if compact else "PartyPanel"
	add_theme_constant_override("separation", 4)
	provider.changed.connect(_rebuild)
	_rebuild()


func _exit_tree() -> void:
	if provider != null and provider.changed.is_connected(_rebuild):
		provider.changed.disconnect(_rebuild)


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if not compact:
		var size_text := ""
		if provider.party is Dictionary:
			size_text = "  %d / %d" % [provider.party.get("members", []).size(), int(provider.party.get("max", 4))]
		add_child(_label("PARTY" + size_text, 15, "title"))
	var party: Variant = provider.party
	if not party is Dictionary:
		add_child(_label("Solo expedition" + ("" if not compact else "\nInvite friends from Social"), 13 if compact else 12, "muted"))
	else:
		for member: Variant in party.get("members", []):
			if member is Dictionary:
				add_child(_member(member))
		if not compact:
			var actions := HBoxContainer.new()
			actions.add_theme_constant_override("separation", 6)
			add_child(actions)
			var leave := _button("LEAVE", provider.leave)
			leave.name = "LeaveParty"
			actions.add_child(leave)
			if provider.is_leader():
				var open := CheckBox.new()
				open.name = "PartyOpen"
				open.text = "Open to friends"
				open.button_pressed = bool(party.get("open", true))
				open.add_theme_font_size_override("font_size", 12)
				open.toggled.connect(provider.set_open)
				actions.add_child(open)
	if compact:
		return
	for invite: Dictionary in provider.invites:
		var row := HBoxContainer.new()
		row.name = "PartyInvite"
		add_child(row)
		var text := _label("%s invites you (%d in party)" % [str(invite.get("from", "")), int(invite.get("size", 1))], 12, "text")
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var party_id := str(invite.get("party", ""))
		row.add_child(_button("✓", func(): provider.answer(party_id, true)))
		row.add_child(_button("✕", func(): provider.answer(party_id, false)))
	if not str(provider.message).is_empty():
		add_child(_label(provider.message, 11, "muted"))


func _member(member: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.name = "Member_" + str(member.get("username", ""))
	row.add_theme_constant_override("separation", 6)
	var lead := "♛ " if member.get("leader", false) else ""
	var who := str(member.get("character", "")) if not str(member.get("character", "")).is_empty() else str(member.get("username", ""))
	var text := lead + who
	if not compact:
		text += "  •  " + (str(member.get("world", "")) if member.get("in_game", false) else "not in game")
	elif not str(member.get("class", "")).is_empty():
		text += "  " + str(member.get("class", ""))
	var label := _label(text, 13, "text" if member.get("in_game", false) or compact else "muted")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var username := str(member.get("username", ""))
	if not compact and provider.is_leader() and username != provider.viewer:
		row.add_child(_button("✕", func(): provider.kick(username)))
	return row


func _label(text: String, font_size: int, role: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	if style != null and style.has_method("label"):
		style.label(label, role, 5 if compact else 0)
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 12)
	button.pressed.connect(action)
	if style != null and style.has_method("button"):
		style.button(button, true)
	return button
