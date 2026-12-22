extends SceneTree

## The Guild panel (guild) and its Chat tab (guild-chat): SOCIAL > GUILD opens it, it joins the
## "guild" channel once per connection, shows the founding form or your guild with the buttons your
## rank allows, answers invites, and the Chat tab sends lines and shows them (also in the HUD chat).
## Switching either module off removes its part.

const App := preload("res://scripts/bootstrap.gd")
const ItemsClientTest := preload("res://tests/items_client_test.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func buttons(root: Node, pattern := "*") -> Array:
	return root.find_children(pattern, "Button", true, false).filter(func(b): return not b.is_queued_for_deletion())


func button(root: Node, text: String) -> Button:
	var found := buttons(root).filter(func(b): return b.text == text)
	return found[0] if not found.is_empty() else null


func texts(root: Node) -> String:
	return " | ".join(root.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()).map(func(l): return l.text))


func social_entries(app) -> Array:
	app.game_screens.toggle_social_flyout(app.game_screens.game_hud)
	var names: Array = buttons(app.game_screens.social_flyout).map(func(b): return b.text)
	app.game_screens.toggle_social_flyout(app.game_screens.game_hud)
	return names


func roster(rank: String) -> Dictionary:
	return {"op": "guild", "rank": rank, "max": 50, "invites": [], "guild": {"id": "g1", "name": "Forge", "world": "Eternal",
		"notice": "Meet at noon", "members": [{"name": "Aria", "class": "Warrior", "rank": "leader", "online": true},
		{"name": "Bram", "class": "Archer", "rank": "officer", "online": false},
		{"name": "Cass", "class": "Cleric", "rank": "member", "online": true}]}}


func _init() -> void:
	await process_frame
	var app = App.new()
	root.add_child(app)
	for i in 4:
		await process_frame
	for id in ["guild", "guild-chat"]:
		check(app.module_manager.get_state(id) == "enabled", "%s is enabled" % id)
	var guild = app.module_manager.modules["guild"]["provider"]
	var world = ItemsClientTest.FakeWorld.new()
	guild.world_override = world
	app.selected_class = "Warrior"
	app.selected_character = "Aria"
	app.show_game()
	await process_frame
	guild.app_tick(0.0, app)
	check(world.sent == [{"op": "join"}], "it joins the guild channel once")
	guild.app_tick(0.0, app)
	check(world.sent.size() == 1, "and not again on the same connection")
	check("GUILD" in social_entries(app), "SOCIAL has a GUILD entry")
	# SOCIAL > GUILD opens the panel.
	app.game_screens.toggle_social_flyout(app.game_screens.game_hud)
	button(app.game_screens.social_flyout, "GUILD").pressed.emit()
	await process_frame
	check(is_instance_valid(guild.panel) and world.sent.back() == {"op": "view"}, "GUILD opens the Guild panel and asks for the view")
	check("Loading" in texts(guild.panel), "it says it is loading until the view arrives")
	# No guild: an invite and the founding form.
	world.handler.call({"op": "guild", "guild": null, "rank": "", "max": 50, "invites": [{"guild": "g7", "name": "Iron Wolves", "from": "Dov"}]})
	await process_frame
	check("You are not in a guild." in texts(guild.panel) and "Dov invites you to Iron Wolves" in texts(guild.panel), "without a guild it shows your invites")
	button(guild.panel, "ACCEPT").pressed.emit()
	check(world.sent.back() == {"op": "accept", "guild": "g7"}, "ACCEPT answers that invite")
	var name_field: LineEdit = guild.panel.find_children("*", "LineEdit", true, false)[0]
	name_field.text = "Forge"
	button(guild.panel, "FOUND").pressed.emit()
	check(world.sent.back() == {"op": "create", "name": "Forge"}, "FOUND asks to found the guild")
	world.handler.call({"op": "denied", "reason": "taken"})
	check("That guild name is taken." in texts(guild.panel), "a refusal is explained")
	# As leader: notice, invite, rank buttons on others, none on yourself.
	world.handler.call(roster("leader"))
	await process_frame
	var shown := texts(guild.panel)
	check("Forge   •   Eternal   •   3 / 50 members" in shown, "the heading shows name, version and size: %s" % shown)
	check("● Aria   Warrior   Leader" in shown and "○ Bram   Archer   Officer" in shown, "the roster shows who is online and their rank")
	check(buttons(guild.panel.find_child("Member_Aria", true, false)).is_empty(), "no buttons on your own row")
	var bram: Array = buttons(guild.panel.find_child("Member_Bram", true, false)).map(func(b): return b.text)
	var cass: Array = buttons(guild.panel.find_child("Member_Cass", true, false)).map(func(b): return b.text)
	check(bram == ["DEMOTE", "LEADER", "REMOVE"] and cass == ["PROMOTE", "LEADER", "REMOVE"], "the leader can demote, promote, hand on and remove: %s %s" % [bram, cass])
	button(guild.panel.find_child("Member_Cass", true, false), "PROMOTE").pressed.emit()
	check(world.sent.back() == {"op": "promote", "name": "Cass"}, "PROMOTE asks for that member")
	check(button(guild.panel, "INVITE") != null and button(guild.panel, "SAVE") != null, "leaders invite and write the notice")
	check(button(guild.panel, "LEAVE GUILD") != null and button(guild.panel, "DISBAND GUILD") != null, "the leader of a full guild sees leave and disband")
	# As an officer: only members can be removed. As a member: no tools.
	app.selected_character = "Bram"
	world.handler.call(roster("officer"))
	await process_frame
	check(buttons(guild.panel.find_child("Member_Aria", true, false)).is_empty(), "officers have no buttons on the leader")
	check(buttons(guild.panel.find_child("Member_Cass", true, false)).map(func(b): return b.text) == ["REMOVE"], "officers can remove members")
	app.selected_character = "Cass"
	world.handler.call(roster("member"))
	await process_frame
	check(button(guild.panel, "INVITE") == null and button(guild.panel, "SAVE") == null and "Meet at noon" in texts(guild.panel), "members read the notice and have no tools")
	button(guild.panel, "LEAVE GUILD").pressed.emit()
	check(world.sent.back() == {"op": "leave"}, "LEAVE GUILD asks to leave")
	# The chat tab.
	check(buttons(guild.panel, "Tab_*").map(func(b): return b.text) == ["GUILD", "CHAT"], "tabs: guild and chat")
	var hud_lines: Array = []
	app.event_bus.published.connect(func(topic, payload): if topic == "chat.line": hud_lines.append(payload))
	buttons(guild.panel, "Tab_chat")[0].pressed.emit()
	await process_frame
	check("No guild chat yet." in texts(guild.panel), "an empty chat says so")
	var field: LineEdit = guild.panel.find_child("GuildChatField", true, false)
	field.text = "for the forge"
	button(guild.panel, "SEND").pressed.emit()
	check(world.sent.back() == {"op": "chat", "text": "for the forge"} and field.text.is_empty(), "SEND sends the line and clears the box")
	world.handler.call({"op": "chat", "from": "Aria", "rank": "leader", "text": "welcome"})
	await process_frame
	check("Aria: welcome" in texts(guild.panel), "lines show in the tab")
	check(hud_lines.any(func(line): return line["channel"] == "Guild" and line["text"] == "Aria: welcome"), "and in the HUD chat")
	for bad: Variant in [{"op": "guild", "guild": "x", "invites": 5}, {"op": "guild", "guild": {"members": "none"}}, {"op": "chat"}]:
		world.handler.call(bad)
	check(is_instance_valid(guild.panel), "malformed messages break nothing")
	# Switching parts off.
	guild.close_panel()
	check(app.module_manager.disable("guild-chat"), "the chat part switches off")
	guild.open_panel()
	await process_frame
	check(buttons(guild.panel, "Tab_*").map(func(b): return b.text) == ["GUILD"], "without it, only the guild tab")
	guild.close_panel()
	check(app.module_manager.disable("guild"), "guilds switch off")
	check(not "GUILD" in social_entries(app), "without them, SOCIAL has no GUILD entry")
	check(app.module_manager.enable("guild") and app.module_manager.enable("guild-chat"), "both switch back on")
	check("GUILD" in social_entries(app), "and GUILD is back")
	quit(1 if failures > 0 else 0)
