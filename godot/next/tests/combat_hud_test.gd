extends SceneTree

## The combat HUD: the pure rules (art paths, bar mask, icon lists), the snapshot it is given,
## and that it builds and updates its nodes inside a real scene.

const Model := preload("res://modules/combat-hud/hud_model.gd")
const Hud := preload("res://modules/combat-hud/provider.gd")
const ScreenIds := preload("res://scripts/screens/screen_ids.gd")

var failures := 0


class FakeApp:
	var screen
	var ui := CanvasLayer.new()


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func _init() -> void:
	# every promised picture exists as a file
	var missing := 0
	for pair in [["status", Model.STATUSES], ["skills", Model.SKILLS], ["passives", Model.PASSIVES],
			["bosses", Model.BOSSES], ["frames", Model.TIERS], ["bars", ["barrier", "fortify"]]]:
		for id in pair[1]:
			if not FileAccess.file_exists(Model.art_path(pair[0], id)):
				missing += 1
				print("missing art: ", Model.art_path(pair[0], id))
	check(missing == 0, "every status, skill, passive, boss, frame and bar has its picture")
	check(Model.art_path("status", "burning") == "res://modules/combat-hud/art/status/burning.png", "art path is group and id")

	check(is_equal_approx(Model.fraction(50, 100), 0.5) and Model.fraction(5, 0) == 0.0 and Model.fraction(500, 100) == 1.0, "bar fractions are clamped")
	check(Model.mask_rect(1.0).size.x == 0.0, "a full bar hides nothing")
	check(Model.mask_rect(0.0) == Rect2(10, 7, 236, 18), "an empty bar hides the whole inside, not the end caps")
	check(is_equal_approx(Model.mask_rect(0.5).position.x, 128.0), "half a bar starts the cover in the middle")

	check(Model.tier_of({"tier": "boss"}) == "boss" and Model.tier_of({"tier": "nope"}) == "regular" and Model.tier_of({}) == "regular", "unknown tiers fall back to regular")
	check(Model.has_portrait("forge_warden") and not Model.has_portrait("carrion"), "only the three bosses have portraits")
	var rows := Model.status_rows({"burning": 2.5, "chilled": 3.0, "ghost": 9.0, "poisoned": 0.0})
	check(rows.size() == 2 and rows[0]["id"] == "chilled", "statuses: known ids only, longest first")
	check(Model.status_rows("junk").is_empty(), "statuses tolerate junk")
	var abilities := Model.ability_rows(["reactive_armor", "mystery"], {"shock_burst": 4.0})
	check(abilities.size() == 4 and abilities[0]["left"] == 4.0 and abilities[3]["id"] == "reactive_armor", "abilities: three skills with cooldowns, then own passives")

	var spots := Model.layout(Vector2(1519, 701))
	check(spots["bars"].y + 66 <= 701 - 200 and spots["statuses"].y > 220, "on a phone screen the bars sit above the chat feed and below the hint text")
	check(spots["abilities"].x + 4 * 46 < 1519 - 104 and spots["abilities"].y + 40 < 701 - 86, "ability icons stay on screen, above the action bar and left of the Attack button")
	# the provider inside a scene
	var app := FakeApp.new()
	app.screen = ScreenIds.Screen.GAME
	root.add_child(app.ui)
	var hud := Hud.new()
	hud.app_tick(0.0, app)
	check(app.ui.get_child_count() == 0, "nothing is drawn before a snapshot arrives")
	hud.set_snapshot({"me": {"hp": 90, "max": 100, "en": 50, "enmax": 100, "barrier": 20, "fortify": 0,
			"st": {"burning": 3.0}, "passives": ["evasion_matrix"], "cd": {"phase_drive": 6.0}},
			"target": {"k": "forge_warden", "n": "Forge Warden", "lvl": 12, "tier": "boss", "st": {"shocked": 2.0}}})
	hud.app_tick(0.0, app)
	await process_frame
	check(app.ui.get_child_count() == 1, "the HUD builds once a snapshot arrives")
	check(not hud._bars["fortify"]["holder"].visible and hud._bars["barrier"]["holder"].visible, "empty Fortify is hidden and Barrier shows")
	check(is_equal_approx(hud._bars["barrier"]["mask"].position.x, 10.0 + 236.0 * (20.0 / 100.0)), "Barrier at 20% covers the rest of its bar")
	check(not hud._bars.has("life") and not hud._bars.has("energy"), "no Life or Energy bars (the orbs show those)")
	check(hud._status_row.get_child_count() == 1 and hud._ability_row.get_child_count() == 4, "own statuses and abilities are listed")
	check(hud._target_box.get_child_count() == 3, "boss target: portrait, frame and status row")
	hud.set_snapshot({"me": hud.me, "target": {}})
	hud.app_tick(0.0, app)
	await process_frame
	check(hud._target_box.get_child_count() == 0, "no target, no frame")
	app.screen = ScreenIds.Screen.TITLE if ScreenIds.Screen.has("TITLE") else -1
	hud.app_tick(0.0, app)
	await process_frame
	check(hud._root == null, "leaving the game removes the HUD")
	quit(1 if failures > 0 else 0)
