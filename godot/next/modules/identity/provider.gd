extends RefCounted
## Player identity (client): the identity card at the top of the community's left panel, the
## identity section on profile pages (title picker and privacy on your own, the card on others'),
## and the Character Showcase window with a turning 3D preview.
##
## Everything comes from the server's identity module (`/v1/identity/view`); the client only asks.
## UI slots:
##   "social.identity"   the left panel card ({"account", "transport", "style", ...} context)
##   "profile.identity"  the profile section; context "identity_user" is another player's username
##   "hub.rail.featured" FEATURED on the community Home: badges friends earned lately
## Signal `changed` fires when a view or a save arrives.

signal changed

const Card := preload("res://modules/identity/identity_card.gd")
const Section := preload("res://modules/identity/identity_section.gd")
const Showcase := preload("res://modules/identity/showcase_window.gd")
const RailSection := preload("res://scripts/screens/rail_section.gd")
const PRIVACY_PARTS := [["character", "Character"], ["guild", "Guild"], ["playing", "Playing now"], ["gear", "Equipment"]]
const VISIBILITIES := ["public", "friends", "private"]

var transport
var viewer := ""
## username -> the last view the server sent for them.
var views: Dictionary = {}
var message := ""
## The open showcase window, if any (it is the only thing that renders 3D here).
var showcase_window
## The app's event bus (for "actor.hold"), set on enable.
var event_bus
var _manager


func module_enable(manager) -> bool:
	_manager = manager
	event_bus = manager.event_bus
	return manager.register_ui("identity", "social.identity", build_card) \
		and manager.register_ui("identity", "profile.identity", build_section) \
		and manager.register_ui("identity", "hub.rail.featured", build_featured)


func module_disable(_manager) -> bool:
	close_showcase()
	if transport != null and is_instance_valid(transport) and transport.completed.is_connected(_on_reply):
		transport.completed.disconnect(_on_reply)
	transport = null
	views.clear()
	return true


func configure(context: Dictionary) -> void:
	viewer = str(context.get("account", {}).get("username", ""))
	if transport != context.get("transport"):
		if transport != null and is_instance_valid(transport) and transport.completed.is_connected(_on_reply):
			transport.completed.disconnect(_on_reply)
		transport = context.get("transport")
		if transport != null:
			transport.completed.connect(_on_reply)


func build_card(context: Dictionary):
	configure(context)
	var card := Card.new()
	card.provider = self
	card.context = context
	refresh(viewer)
	return card


func build_section(context: Dictionary):
	configure(context)
	var section := Section.new()
	section.provider = self
	section.context = context
	section.username = str(context.get("identity_user", viewer))
	refresh(section.username)
	return section


## FEATURED: friends' recent badges (with the title they unlock); a name opens that profile.
func build_featured(context: Dictionary) -> Control:
	var section := RailSection.make("FEATURED", "/v1/identity/featured", context, func(reply: Dictionary, box) -> void:
		var rows: Array = reply.get("featured", []) if reply.get("featured") is Array else []
		if rows.is_empty():
			box.row_label("Your friends' new badges show here.", 12, "muted")
		for row: Variant in rows:
			if row is Dictionary:
				var who := str(row.get("username", ""))
				var title := str(row.get("title", ""))
				var line: Button = box.row_button("★ %s — %s%s" % [who, str(row.get("name", "")), ("  (" + title + ")") if not title.is_empty() else ""],
					func(): if context.get("open_profile") is Callable: context.open_profile.call(who))
				line.name = "Featured_" + who)
	section.name = "FeaturedAchievements"
	return section


## Asks for a player's identity ("" or your own name for yours).
func refresh(username: String) -> void:
	if transport == null or str(transport.get("session_token")).is_empty():
		return
	var own := username.is_empty() or username == viewer
	transport.call_module("/v1/identity/view" + ("" if own else "?user_id=" + username.uri_encode()), {}, HTTPClient.METHOD_GET)


func view_of(username: String) -> Dictionary:
	return views.get(username if not username.is_empty() else viewer, {})


func save_privacy(part: String, visibility: String) -> void:
	if transport != null and visibility in VISIBILITIES:
		transport.call_module("/v1/identity/privacy", {part: visibility})


func wear_title(id: String) -> void:
	if transport != null:
		transport.call_module("/v1/identity/title", {"title": id})


func open_showcase(username: String, style) -> void:
	close_showcase()
	showcase_window = Showcase.new()
	showcase_window.provider = self
	showcase_window.username = username
	showcase_window.style = style
	var root: Node = Engine.get_main_loop().root if Engine.get_main_loop() is SceneTree else null
	if root != null:
		root.add_child(showcase_window)


## The model a player's character holds for what it wears, from the items module's
## "items.held_model" slot ("" without it or without a weapon).
func held_model_for(username: String) -> String:
	if _manager == null or not _manager.has_ui("items.held_model"):
		return ""
	var slots := {}
	for item: Variant in view_of(username).get("worn", []):
		if item is Dictionary:
			slots[str(item.get("slot", ""))] = {"kind": str(item.get("kind", ""))}
	var path: Variant = _manager.build_ui("items.held_model", {"slots": slots})
	return path if path is String else ""


## Closes the showcase window; its 3D preview stops rendering with it.
func close_showcase() -> void:
	if showcase_window != null and is_instance_valid(showcase_window):
		showcase_window.queue_free()
	showcase_window = null


func _on_reply(result: Dictionary) -> void:
	var path := str(result.get("path", ""))
	if not path.begins_with("/v1/identity/"):
		return
	if not result.get("ok", false):
		message = str(result.get("message", result.get("error", "")))
		changed.emit()
		return
	message = ""
	if path.begins_with("/v1/identity/view"):
		var owner: Dictionary = result.get("owner", {}) if result.get("owner") is Dictionary else {}
		var name := str(owner.get("username", ""))
		if not name.is_empty():
			views[name] = result.duplicate(true)
	elif path == "/v1/identity/privacy" or path == "/v1/identity/title":
		refresh(viewer)
		return
	changed.emit()


## "Level 23 Archer · Rebirth 1 · Seasonal" for a view's character, or "".
static func character_line(view: Dictionary) -> String:
	var character: Variant = view.get("character")
	if not character is Dictionary:
		return ""
	var line := "Level %d %s" % [int(character.get("level", 1)), str(character.get("class", ""))]
	if int(character.get("rebirths", 0)) > 0:
		line += "  •  Rebirth %d" % int(character["rebirths"])
	return line + "  •  " + str(character.get("world", "Eternal"))
