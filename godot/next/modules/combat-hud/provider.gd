extends RefCounted
## Combat HUD (client). Draws the extra combat information the server's snapshot carries:
## Energy, Barrier and Fortify bars, the player's status icons, skill and passive icons with
## cooldowns, and a frame for the target with its tier, statuses and (for bosses) a portrait.
## It only displays; the server decides everything. Without art it falls back to plain text.
##
## It hears the combat client through the event bus topic "combat.snapshot" (payload:
## {"me": {...}, "target": {...}}); with the combat client off it shows nothing.

const Model := preload("res://modules/combat-hud/hud_model.gd")
const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const TOPIC := "combat.snapshot"
const TIER_COLORS := {"regular": "#ABB4BF", "elite": "#269AFF", "enhanced": "#BB58FF", "boss": "#FF781B",
	"uber": "#FF283C", "world": "#FFCE39"}
const ICON := Vector2(40, 40)

var me: Dictionary = {}
var target: Dictionary = {}
var _events
var _root: Control
var _bars: Dictionary = {}
var _bars_holder: Control
var _status_row: HBoxContainer
var _ability_row: HBoxContainer
var _target_box: VBoxContainer
var _texture_cache: Dictionary = {}


func module_enable(manager) -> bool:
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
	return true


func module_disable(_manager) -> bool:
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	_clear()
	return true


func _on_event(topic: String, payload: Dictionary) -> void:
	if topic == TOPIC:
		set_snapshot(payload)


func set_snapshot(payload: Dictionary) -> void:
	me = payload.get("me", {}) if payload.get("me") is Dictionary else {}
	target = payload.get("target", {}) if payload.get("target") is Dictionary else {}


func app_tick(_delta: float, app) -> void:
	if app.screen != ScreenIds.Screen.GAME or me.is_empty():
		_clear()
		return
	if _root == null:
		_build(app.ui)
	refresh()


## The picture for an id, or null when the art is not in this build.
func texture(group: String, id: String) -> Texture2D:
	var path := Model.art_path(group, id)
	if not _texture_cache.has(path):
		_texture_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _texture_cache[path]


func _build(layer: Node) -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_root)
	var bars := Control.new()
	_root.add_child(bars)
	_bars_holder = bars
	## Life, with Barrier and Fortify drawn over it at the same spot, then Energy below.
	for id in ["life", "barrier", "fortify"]:
		_bars[id] = _make_bar(bars, id, Vector2.ZERO)
	_bars["energy"] = _make_bar(bars, "energy", Vector2(0, Model.BAR_SIZE.y + 2))
	_status_row = _row()
	_ability_row = _row()
	_target_box = VBoxContainer.new()
	_target_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_target_box)


## Puts the pieces where Model.layout says for this screen size.
func place(view: Vector2) -> void:
	var spots := Model.layout(view)
	_bars_holder.position = spots["bars"]
	_status_row.position = spots["statuses"]
	_ability_row.position = spots["abilities"]
	_target_box.position = spots["target"]


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	_root.add_child(row)
	return row


## A bar is its full picture plus a dark strip that hides the empty part.
func _make_bar(parent: Control, id: String, at: Vector2) -> Dictionary:
	var holder := Control.new()
	holder.position = at
	holder.custom_minimum_size = Model.BAR_SIZE
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	var picture := TextureRect.new()
	picture.texture = texture("bars", id)
	picture.size = Model.BAR_SIZE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(picture)
	var mask := ColorRect.new()
	mask.color = Color("#0a0d14")
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(mask)
	return {"holder": holder, "picture": picture, "mask": mask}


func _set_bar(id: String, frac: float, solid: bool) -> void:
	var bar: Dictionary = _bars[id]
	bar["holder"].visible = solid or frac > 0.0
	if solid:
		var area := Model.mask_rect(frac)
		bar["mask"].position = area.position
		bar["mask"].size = area.size
	else:
		## Barrier and Fortify lay over the bar; they fade with how much is left.
		bar["mask"].size = Vector2.ZERO
		bar["picture"].modulate.a = 0.35 + 0.65 * frac


func refresh() -> void:
	place(_root.get_viewport_rect().size)
	var life_max := float(me.get("max", 0))
	_set_bar("life", Model.fraction(float(me.get("hp", 0)), life_max), true)
	_set_bar("energy", Model.fraction(float(me.get("en", 0)), float(me.get("enmax", 0))), true)
	_set_bar("barrier", Model.fraction(float(me.get("barrier", 0)), life_max), false)
	_set_bar("fortify", Model.fraction(float(me.get("fortify", 0)), life_max), false)
	_fill_icons(_status_row, Model.status_rows(me.get("st")).map(
		func(r): return {"id": r["id"], "group": "status", "left": r["left"], "label": "%.0f" % r["left"]}))
	_fill_icons(_ability_row, Model.ability_rows(me.get("passives"), me.get("cd")).map(
		func(r): return {"id": r["id"], "group": r["group"], "left": r["left"],
			"label": ("%.0f" % ceilf(r["left"])) if r["left"] > 0.0 else ""}))
	_fill_target()


func _fill_icons(row: HBoxContainer, items: Array) -> void:
	for child in row.get_children():
		child.queue_free()
	for item in items:
		row.add_child(_icon(item))


func _icon(item: Dictionary) -> Control:
	var cell := Control.new()
	cell.custom_minimum_size = ICON
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var picture := texture(item["group"], item["id"])
	if picture != null:
		var view := TextureRect.new()
		view.texture = picture
		view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		view.size = ICON
		view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(view)
		if float(item["left"]) > 0.0 and item["group"] == "skills":
			view.modulate = Color(0.35, 0.35, 0.4)
	else:
		item["label"] = str(item["id"]).substr(0, 3).to_upper()
	if str(item.get("label", "")) != "":
		var text := Label.new()
		text.text = item["label"]
		text.size = ICON
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(text)
	return cell


func _fill_target() -> void:
	for child in _target_box.get_children():
		child.queue_free()
	if target.is_empty():
		return
	var kind := str(target.get("k", ""))
	var tier := Model.tier_of(target)
	if Model.has_portrait(kind) and texture("bosses", kind) != null:
		var portrait := TextureRect.new()
		portrait.texture = texture("bosses", kind)
		portrait.custom_minimum_size = Vector2(256, 256)
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_target_box.add_child(portrait)
	var frame := Control.new()
	frame.custom_minimum_size = Model.BAR_SIZE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art := texture("frames", tier)
	if art != null:
		var picture := TextureRect.new()
		picture.texture = art
		picture.size = Model.BAR_SIZE
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(picture)
	var name_label := Label.new()
	name_label.text = "%s  %d" % [str(target.get("n", "")).substr(0, 24), int(target.get("lvl", 1))]
	name_label.size = Vector2(216, 18)
	name_label.position = Vector2(20, 7)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_color_override("font_color", Color(TIER_COLORS[tier]))
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(name_label)
	_target_box.add_child(frame)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for item in Model.status_rows(target.get("st")):
		row.add_child(_icon({"id": item["id"], "group": "status", "left": item["left"], "label": "%.0f" % item["left"]}))
	_target_box.add_child(row)


func _clear() -> void:
	if _root != null:
		_root.queue_free()
		_root = null
		_bars = {}
