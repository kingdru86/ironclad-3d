extends "res://scripts/module_page.gd"
## The Groups page: your groups, invitations, public groups to join, and a form to start one.
## Selecting one of your groups shows its members and, for the owner, invite and remove tools.
## All rules (who may join, invite, remove or delete) are enforced by the server; this page
## only shows the buttons and reports the server's answer.

var _lists: VBoxContainer
var _detail: VBoxContainer
var _name_field: LineEdit
var _description_field: LineEdit
var _invite_only: CheckBox
var _selected := ""


## Builds the static parts (title, create form, empty lists).
func _ready() -> void:
	add_child(heading("GROUPS"))
	_lists = VBoxContainer.new()
	_lists.add_theme_constant_override("separation", 6)
	add_child(_lists)
	_detail = VBoxContainer.new()
	add_child(_detail)
	add_child(section("START A GROUP"))
	_name_field = field("Group name (3 to 32 characters)")
	add_child(_name_field)
	_description_field = field("Description (optional)")
	add_child(_description_field)
	_invite_only = CheckBox.new()
	_invite_only.text = "Invitation only"
	add_child(_invite_only)
	add_child(button("CREATE GROUP", _create))


## Asks the server for the lists (and the open group, if any).
func refresh() -> void:
	ask("/v1/groups/list", {}, HTTPClient.METHOD_GET)
	if _selected != "":
		ask("/v1/groups/detail?id=" + _selected.uri_encode(), {}, HTTPClient.METHOD_GET)


## Draws a list reply, or an open group's detail, or refreshes after a change.
func handle_reply(result: Dictionary) -> void:
	if not result.get("ok", false):
		say(str(result.get("message", result.get("error", "That did not work."))))
		return
	var path := str(result.get("path", ""))
	if path == "/v1/groups/list":
		_draw_lists(result)
	elif path.begins_with("/v1/groups/detail"):
		_draw_detail(result["group"] if typeof(result.get("group")) == TYPE_DICTIONARY else {})
	else:
		say("Done.")
		refresh()


## Rebuilds the three lists: yours, invitations and public groups.
func _draw_lists(result: Dictionary) -> void:
	clear(_lists)
	_group_rows("YOUR GROUPS", result.get("mine", []), "OPEN", func(group): _open(group))
	_group_rows("INVITATIONS", result.get("invitations", []), "JOIN", func(group): ask("/v1/groups/join", {"id": group["id"]}))
	_group_rows("PUBLIC GROUPS", result.get("discover", []), "JOIN", func(group): ask("/v1/groups/join", {"id": group["id"]}))


## One titled list. Entries that are not dictionaries are skipped.
func _group_rows(title: String, groups, action_text: String, action: Callable) -> void:
	_lists.add_child(section(title))
	var shown := 0
	for group in groups if typeof(groups) == TYPE_ARRAY else []:
		if typeof(group) != TYPE_DICTIONARY:
			continue
		shown += 1
		var text := "%s  (%d members)" % [str(group.get("name", "")), int(group.get("member_count", 0))]
		_lists.add_child(row([label(text, 13), button(action_text, action.bind(group))]))
	if shown == 0:
		_lists.add_child(label("Nothing here yet.", 12, "muted"))


## Opens one of your groups.
func _open(group: Dictionary) -> void:
	_selected = str(group.get("id", ""))
	refresh()


## Shows the open group: description, members, and for the owner the invite and remove tools.
func _draw_detail(group: Dictionary) -> void:
	clear(_detail)
	if group.is_empty():
		return
	_detail.add_child(section(str(group.get("name", ""))))
	_detail.add_child(label(str(group.get("description", "")), 12, "muted"))
	var is_owner := bool(group.get("is_owner", false))
	for member in group.get("members", []) if typeof(group.get("members")) == TYPE_ARRAY else []:
		if typeof(member) != TYPE_DICTIONARY:
			continue
		var line := [label(str(member.get("username", "")), 12)]
		if is_owner and str(member.get("username", "")) != str(group.get("owner", "")):
			line.append(button("REMOVE", func(): ask("/v1/groups/remove", {"id": group["id"], "user_id": str(member.get("user_id", ""))})))
		_detail.add_child(row(line))
	if is_owner:
		var invite := field("Player ID or name to invite")
		_detail.add_child(row([invite, button("INVITE", func(): ask("/v1/groups/invite", {"id": group["id"], "user_id": invite.text}))]))
		_detail.add_child(button("DELETE GROUP", func(): _selected = ""; ask("/v1/groups/delete", {"id": group["id"]}); clear(_detail)))
	else:
		_detail.add_child(button("LEAVE GROUP", func(): _selected = ""; ask("/v1/groups/leave", {"id": group["id"]}); clear(_detail)))


## Sends the create form.
func _create() -> void:
	ask("/v1/groups/create", {"name": _name_field.text, "description": _description_field.text, "visibility": "invite" if _invite_only.button_pressed else "public"})
	_name_field.text = ""
	_description_field.text = ""
