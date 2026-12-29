extends SceneTree

## Appearance, client side: the mesh builder (hidden body, joined gear, colours), what the parent
## asks of actor-motion and hears back, other players arriving and leaving, the picker, capes, gear
## with no model yet, and every part switched off.

const Parent := preload("res://modules/appearance/provider.gd")
const Wardrobe := preload("res://modules/appearance/wardrobe.gd")
const Skin3 := preload("res://modules/appearance/skin/provider.gd")
const Hair := preload("res://modules/appearance/hair/provider.gd")
const SkinPart := preload("res://modules/appearance/skin/provider.gd")
const GearPart := preload("res://modules/appearance/gear/provider.gd")
const Cape := preload("res://modules/appearance/cape/provider.gd")
const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const MALE := "res://modules/appearance/bodies/male_lod1.glb"

var failures := 0


class Bus:
	signal published(topic, payload)
	var seen: Array = []

	func publish(topic: String, payload: Dictionary) -> void:
		seen.append([topic, payload])
		published.emit(topic, payload)

	func last(topic: String, key: String, hand := "") -> Dictionary:
		for i in range(seen.size() - 1, -1, -1):
			if seen[i][0] == topic and seen[i][1].get("key") == key and (hand.is_empty() or seen[i][1].get("hand") == hand):
				return seen[i][1]
		return {}


class Manager:
	var event_bus := Bus.new()
	var modules := {}
	var slots := {}

	func register_ui(_owner: String, slot: String, factory: Callable) -> bool:
		slots[slot] = factory
		return true


class World:
	var session := 1
	var sent: Array = []
	var handler: Callable

	func listen(_channel: String, callable: Callable) -> void:
		handler = callable

	func unlisten(_channel: String) -> void:
		handler = Callable()

	func is_online() -> bool:
		return true

	func my_id() -> int:
		return 1

	func send(_channel: String, message: Dictionary, _reliable := true) -> bool:
		sent.append(message)
		return true


class App:
	var screen = ScreenIds.Screen.GAME


class Rig:
	var manager := Manager.new()
	var world := World.new()
	var app := App.new()
	var parent := Parent.new()
	var parts := {}


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	test_wardrobe()
	test_messages()
	test_gear()
	test_dressed_kinds()
	test_parts_off()
	await test_cape()
	await test_picker()
	print("appearance client failures: ", failures)
	quit(1 if failures else 0)


func start(parts := ["skin", "hair", "gear", "cape"]) -> Rig:
	var rig := Rig.new()
	rig.parent.world_override = rig.world
	rig.parent.module_enable(rig.manager)
	rig.manager.modules["appearance"] = {"provider": rig.parent}
	for part: String in parts:
		rig.parts[part] = {"skin": Skin3, "hair": Hair, "gear": GearPart, "cape": Cape}[part].new()
		rig.parts[part].module_enable(rig.manager)
	rig.parent.app_tick(0.1, rig.app)
	return rig


## Stands a body in the tree the way actor-motion does, and tells the parent.
func stand(rig: Rig, key: String) -> Node3D:
	var path: String = rig.manager.event_bus.last("actor.body", key)["model"]
	var model: Node3D = load(path).instantiate()
	root.add_child(model)
	rig.manager.event_bus.publish("actor.built", {"key": key, "kind": "player", "path": path, "model": model})
	for i in 4:
		rig.parent.app_tick(0.1, rig.app)
	return model


func skeleton(model: Node3D) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]


func triangles(mesh: ArrayMesh) -> int:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3


func has_color(mesh: ArrayMesh, color: Color) -> bool:
	for found: Color in mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
		if Wardrobe._same(found, color):
			return true
	return false


func test_wardrobe() -> void:
	var wardrobe := Wardrobe.new()
	var body := wardrobe.source(MALE)
	for region: String in ["hair", "head", "shoulders", "chassis", "arms", "hands", "legs", "drive"]:
		check(body["regions"].has(region), "the body has a %s region" % region)
	var plain := wardrobe.mesh_for(MALE, {"body": "male"})
	check(triangles(plain) == body["regions"].size() and has_color(plain, Wardrobe.SKIN), "the plain body is whole and in its own colours")
	check(plain.surface_get_material(0) is ShaderMaterial and plain.surface_get_material(0).shader == preload("res://modules/appearance/ember.gdshader"), "the wardrobe uses Ember lighting")
	var dyed := wardrobe.mesh_for(MALE, {"swaps": {Wardrobe.HAIR: Color.WHITE}})
	var mask: PackedVector2Array = plain.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	check(mask.has(Vector2.RIGHT) and mask.has(Vector2.ZERO) and mask == dyed.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2], "hair highlights survive dye swaps")
	var tan := wardrobe.mesh_for(MALE, {"body": "male", "swaps": {Wardrobe.SKIN: Color("ff0000")}})
	check(has_color(tan, Color("ff0000")) and not has_color(tan, Wardrobe.SKIN) and has_color(tan, Wardrobe.HAIR), "a colour swap changes only that colour")
	check(has_color(wardrobe.mesh_for(MALE, {"body": "male"}), Wardrobe.SKIN), "and never the shared original")
	# The upper arm is split: shoulders worn alone leave the arm below the pad.
	var regions: PackedStringArray = wardrobe.source(MALE)["regions"]
	check(not regions.has("upper_arm") and regions.has("shoulders") and regions.has("arms"), "the upper arm is shared out between shoulders and arms")
	var arms_left: int = wardrobe.mesh_for(MALE, {"body": "male", "hide": ["shoulders"]}).surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()
	var arms_gone: int = wardrobe.mesh_for(MALE, {"body": "male", "hide": ["shoulders", "arms"]}).surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()
	check(arms_left > arms_gone, "shoulders alone keep the arm under them")
	var recipe := {"body": "male", "hide": ["drive"], "pieces": [{"path": "res://modules/appearance/gear/models/plate01_boots.glb", "swaps": {}}]}
	var started := Time.get_ticks_usec()
	var booted := wardrobe.mesh_for(MALE, recipe)
	print("built in %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	check(booted.surface_get_material(0) == plain.surface_get_material(0) and booted.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2][-1] == Vector2.ZERO, "added equipment shares lighting without hair highlights")
	var hidden: int = Array(body["regions"]).count("drive")
	var piece: int = wardrobe.source(recipe["pieces"][0]["path"])["arrays"][Mesh.ARRAY_INDEX].size() / 3
	check(booted.get_surface_count() == 1 and triangles(booted) == triangles(plain) - hidden + piece, "boots replace the feet in one mesh")
	check(wardrobe.mesh_for(MALE, recipe.duplicate(true)) == booted, "the same look shares one mesh")
	var bones: PackedInt32Array = booted.surface_get_arrays(0)[Mesh.ARRAY_BONES]
	check(Array(bones).max() < body["names"].size(), "gear bones are numbered like the body's")
	check(wardrobe.source("res://nothing.glb").is_empty() and wardrobe.mesh_for("res://nothing.glb", recipe) == null, "a missing model is refused quietly")
	for i in Wardrobe.KEEP_MESHES + 5:
		wardrobe.mesh_for(MALE, {"body": "male", "hide": ["drive"], "n": i})
	check(wardrobe._finished.size() <= Wardrobe.KEEP_MESHES, "old meshes are let go")


func test_messages() -> void:
	var rig := start()
	var bus: Bus = rig.manager.event_bus
	check(rig.world.sent == [{"op": "join", "look": {}}], "joins once per connection")
	check(str(bus.last("actor.body", "local")["model"]) == MALE, "stands in the default body before the server answers")
	rig.world.handler.call({"op": "look", "id": 1, "look": {"body": "female", "skin": "deep"}})
	check(str(bus.last("actor.body", "local")["model"]).ends_with("female_lod1.glb"), "our own id is the local player")
	rig.world.handler.call({"op": "looks", "list": [{"id": 7, "look": {"body": "male", "skin": "ebony"}}, "junk", {"id": 8}]})
	check(rig.parent.looks.keys() == ["local", "p7"], "others are listed; broken entries are skipped")
	var model := stand(rig, "p7")
	var shown: MeshInstance3D = skeleton(model).get_node("Look1")
	check(has_color(shown.mesh, Color(Skin3.TONES["ebony"])), "another player is dressed in their look")
	check(skeleton(model).has_node("Look2") and not skeleton(model).get_node("Player").visible, "with a lighter body for a distance, and the raw one hidden")
	rig.world.handler.call({"op": "look", "id": 7, "look": {"body": 5, "skin": [], "gear": "x", "hold": 3, "cape": ["a"]}})
	for i in 3:
		rig.parent.app_tick(0.1, rig.app)
	check(has_color(skeleton(model).get_node("Look1").mesh, Wardrobe.SKIN), "nonsense falls back to the plain body")
	rig.world.handler.call({"op": "gone", "id": 7})
	check(not rig.parent.looks.has("p7") and bus.last("actor.body", "p7")["model"] == "", "leaving clears them")
	bus.publish("character.play", {"look": {"body": "female"}})
	rig.app.screen = ScreenIds.Screen.TITLE
	rig.parent.app_tick(0.1, rig.app)
	check(rig.parent.looks.is_empty(), "leaving the game clears everyone")
	rig.app.screen = ScreenIds.Screen.GAME
	rig.world.session = 2
	rig.parent.app_tick(0.1, rig.app)
	check(rig.world.sent[-1] == {"op": "join", "look": {"body": "female"}}, "a new session sends what was picked at creation")
	rig.parent.save({"body": "male", "skin": "fair", "gear": {"head": [0, 4]}})
	check(rig.world.sent[-1] == {"op": "choose", "look": {"body": "male", "skin": "fair"}}, "only pickable things are ever asked for")
	model.free()


func test_gear() -> void:
	var rig := start()
	var bus: Bus = rig.manager.event_bus
	var model := stand(rig, "local")
	var rack := skeleton(model)
	var bare := triangles(rack.get_node("Look1").mesh)
	rig.world.handler.call({"op": "look", "id": 1, "look": {"gear": {"chassis": [0, 4]}, "hold": {"main": "sword", "off": "dagger"}}})
	rig.parent.app_tick(0.1, rig.app)
	check(triangles(rack.get_node("Look1").mesh) != bare and has_color(rack.get_node("Look1").mesh, Color("da7cff")), "a Mythic chest shows with Mythic trim")
	check(str(bus.last("actor.hold", "local", "left")["model"]).ends_with("dagger.glb") and str(bus.last("actor.hold", "local", "right")["model"]) == GearPart.BLADE, "one weapon in each hand, each with its own model")
	rig.world.handler.call({"op": "look", "id": 1, "look": {"gear": {}, "hold": {"main": "bow"}}})
	rig.parent.app_tick(0.1, rig.app)
	check(triangles(rack.get_node("Look1").mesh) == bare and str(bus.last("actor.hold", "local", "right")["model"]).ends_with("bow.glb") and bus.last("actor.hold", "local", "right")["grip"] == "stand" and bus.last("actor.hold", "local", "left")["model"] == "", "armour taken off; the bow is carried upright and the off-hand is empty")
	check(GearPart.grip_for("orb") == "float" and GearPart.grip_for("tome") == "float_read" and GearPart.grip_for("staff") == "two_hand" and GearPart.grip_for("crossbow") == "upright" and GearPart.grip_for("sword") == "", "orbs and tomes float, staves are held in both hands, blades point ahead")
	check(GearPart.model_for("legs", 3, "male").ends_with("plate01_legs.glb"), "a style with no file for a piece borrows the first one")
	for row in [["chest", 1, "leather01_chest.glb"], ["chest", 2, "cloth01_chest.glb"], ["chest", 4, "dress01_chest.glb"], ["head", 7, "hat01_head.glb"], ["head", 8, "cap01_head.glb"]]:
		check(GearPart.model_for(row[0], row[1], "female").ends_with(row[2]), "style %d dresses the %s in %s" % [row[1], row[0], row[2]])
	check(GearPart.model_for("no_such_piece", 0, "male") == "", "a piece with no file shows the plain body")
	for family: int in GearPart.FAMILIES:
		for style: int in range(1, GearPart.FAMILY_STYLES):
			for piece: String in GearPart.PIECES.values():
				var styled := GearPart.model_for(piece, family, "male", style)
				var want := "%s%02d_%s" % [str(GearPart.STYLES[family]).trim_suffix("01"), style + 1, piece]
				check(styled.get_file().begins_with(want), "style %d of %s has its %s (%s)" % [style, GearPart.STYLES[family], piece, styled.get_file()])
	check(GearPart.model_for("chest", 4, "male", 3).ends_with("dress01_chest.glb") and GearPart.model_for("chest", 0, "male", 40).ends_with("plate08_chest.glb"), "townsfolk clothes have no later styles; too big a style is the last one")
	# Same ids and order as the server's appearance-skin config.
	check(SkinPart.TONES.keys() == ["porcelain", "fair", "warm", "olive", "tan", "bronze", "chestnut", "brown", "deep", "ebony"], "ten skin tones, lightest to deepest")
	for piece: String in GearPart.PIECES.values():
		var path := GearPart.model_for(piece, 0, "female")
		check(not rig.parent.wardrobe.source(path).is_empty(), "%s is usable" % path.get_file())
	model.free()


## Guards and bandits stand on a character body and are dressed for their kind.
func test_dressed_kinds() -> void:
	var rig := start()
	var bus: Bus = rig.manager.event_bus
	var stand_in := Node3D.new()
	root.add_child(stand_in)
	for row in [["m7", "town_guard", "sword"], ["m8", "bandit", "axe"], ["m9", "bandit_chief", "greataxe"]]:
		bus.publish("actor.built", {"key": row[0], "kind": row[1], "path": "res://modules/actor-motion/Player.glb", "model": stand_in})
		check(rig.parent.looks.get(row[0]) == rig.parent.KIND_LOOKS[row[1]] and str(bus.last("actor.body", row[0])["model"]).contains("/bodies/"), "a %s is dressed for its kind" % row[1])
		check(str(rig.parent.KIND_LOOKS[row[1]]["hold"]["main"]) == row[2], "a %s carries a %s" % [row[1], row[2]])
	bus.publish("actor.built", {"key": "m10", "kind": "scrap_raider", "path": "res://modules/actor-motion/ScrapRaider.glb", "model": stand_in})
	check(not rig.parent.looks.has("m10"), "other monsters keep their own models")
	stand_in.free()


func test_parts_off() -> void:
	var bare := start([])
	check(bare.parent.options().size() == 1 and bare.parent.options()[0]["key"] == "body", "the parent works alone, with only the body to pick")
	var rig := start()
	check(rig.parent.options().size() == 3, "body, skin and hair can be picked")
	rig.world.handler.call({"op": "look", "id": 1, "look": {"skin": "ebony", "gear": {"drive": [0, 0]}}})
	var model := stand(rig, "local")
	var shown: MeshInstance3D = skeleton(model).get_node("Look1")
	rig.parts["skin"].module_disable(rig.manager)
	rig.parent.app_tick(0.1, rig.app)
	check(has_color(shown.mesh, Wardrobe.SKIN), "without the skin part everyone has the painted skin; the rest stays")
	rig.parts["gear"].module_disable(rig.manager)
	rig.parent.app_tick(0.1, rig.app)
	check(triangles(shown.mesh) == rig.parent.wardrobe.source(MALE)["regions"].size(), "without the gear part the body is whole")
	rig.parent.module_disable(rig.manager)
	check(rig.manager.event_bus.last("actor.body", "local")["model"] == "" and not rig.world.handler.is_valid(), "off, the usual figure is back and nothing listens")
	check(GearPart.new().module_enable(Manager.new()), "a part without its parent does nothing")
	model.free()


func test_cape() -> void:
	var rig := start()
	var model := stand(rig, "local")
	var rack := skeleton(model)
	var bones := rack.get_bone_count()
	rig.world.handler.call({"op": "look", "id": 1, "look": {"cape": [0, 2]}})
	rig.parent.app_tick(0.1, rig.app)
	check(rack.get_bone_count() == bones + 9 and rack.has_node("Cape") and rack.has_node("CapeSway"), "a cape brings its nine bones and swings")
	# Spring bones move after the animation, which only something attached to the bone can see.
	var tip := BoneAttachment3D.new()
	tip.bone_name = "Cape_C_3"
	rack.add_child(tip)
	for i in 30:
		await process_frame
	var hanging := rack.to_local(tip.global_position)
	for i in 20:
		model.position.z += 0.12
		await process_frame
	var moving := rack.to_local(tip.global_position)
	print("cape tip moved %.3f m" % moving.distance_to(hanging))
	check(moving.z < hanging.z - 0.02, "it trails behind when the player moves")
	tip.free()
	rig.world.handler.call({"op": "look", "id": 1, "look": {}})
	rig.parent.app_tick(0.1, rig.app)
	check(not rack.has_node("Cape") and not rack.has_node("CapeSway"), "and comes off")
	rig.world.handler.call({"op": "look", "id": 1, "look": {"cape": [0, 0]}})
	rig.parent.app_tick(0.1, rig.app)
	check(rack.get_bone_count() == bones + 9 and rack.has_node("Cape"), "putting it on again adds no more bones")
	model.free()


func test_picker() -> void:
	var rig := start()
	var picked := {}
	var preview: Control = rig.manager.slots["character.preview"].call({"picked": picked})
	var body_page: Control = rig.manager.slots["character.page.20_body"].call({"picked": picked})
	var hair_page: Control = rig.manager.slots["character.page.30_hair"].call({"picked": picked})
	for node: Control in [preview, body_page, hair_page]:
		root.add_child(node)
	await process_frame
	check(preview.find_child("Pick_*", true, false) == null and preview.figure != null, "the preview is only the figure")
	check(body_page.get_meta("page_title") == "BODY & SKIN" and hair_page.get_meta("page_title") == "HAIR", "each look page has its title")
	check(body_page.find_child("Pick_body", true, false) != null and body_page.find_child("Pick_skin", true, false).get_child_count() == Skin3.TONES.size() and body_page.find_child("Pick_hair", true, false) == null, "body and skin tones on one page")
	check(hair_page.find_child("Pick_hair", true, false) != null and hair_page.find_child("Pick_body", true, false) == null, "hair on its own page")
	body_page.find_child("Pick_body", true, false).get_node("female").pressed.emit()
	hair_page.find_child("Pick_hair", true, false).get_node("white").pressed.emit()
	check(picked == {"body": "female", "hair": "white"}, "picks are written down")
	await process_frame
	check(has_color(skeleton(preview.figure).get_node("Look1").mesh, Color(Hair.COLORS["white"])), "and the preview shows picks made on any page")
	var server: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://localworld/modules/appearance/skin/manifest.json"))
	check(server["config"]["defaults"]["values"] == Skin3.TONES.keys(), "skin tones match the server's list")
	server = JSON.parse_string(FileAccess.get_file_as_string("res://localworld/modules/appearance/hair/manifest.json"))
	check(server["config"]["defaults"]["values"] == Hair.COLORS.keys(), "hair colours match the server's list")
	for node: Control in [preview, body_page, hair_page]:
		node.free()
