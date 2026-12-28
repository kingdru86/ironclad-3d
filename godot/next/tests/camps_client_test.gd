extends SceneTree

## Camps (client): the camps the server lists with "ready" are drawn once each, with their tents,
## fire, crates, tinted banner, palisade ring (gap toward town) and barricades; bad rows are skipped;
## switched off, they are gone.

const App := preload("res://scripts/bootstrap.gd")
const Camps := preload("res://modules/camps/provider.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func props(camp: Node3D, prop: String) -> Array:
	return camp.get_children().filter(func(n): return n.scene_file_path.ends_with("/%s.glb" % prop))


func _init() -> void:
	await process_frame
	var app = App.new()
	root.add_child(app)
	for i in 4:
		await process_frame
	check(app.module_manager.get_state("camps") == "enabled", "camps is enabled")
	var camps = app.module_manager.modules["camps"]["provider"]
	app.selected_class = "Warrior"
	app.show_game()
	await process_frame
	camps.app_tick(0.0, app)
	app.module_manager.event_bus.publish("combat.ready", {"op": "ready", "camps": [
		{"id": "crows_rest", "name": "Crow's Rest", "p": [215.0, -215.0]},
		{"id": "rotten_mill", "name": "Rotten Mill", "p": [-225.0, 210.0]},
		{"id": "", "p": [1, 2]}, {"id": "bad", "p": "here"}]})
	check(camps.drawn.size() == 2, "two camps drawn; bad rows skipped")
	var crow: Node3D = camps.drawn["crows_rest"]
	check(crow.position == Vector3(215, 0, -215) and crow.get_parent() == app.world_root, "a camp stands where the server says")
	check(props(crow, "tent").size() == 2 and props(crow, "campfire").size() == 1 and props(crow, "crates").size() == 2 and props(crow, "banner").size() == 1, "tents, a campfire, crates and a banner")
	check(props(crow, "palisade").size() == Camps.SECTIONS - Camps.GATE_GAP and props(crow, "spike_barricade").size() == 2, "a palisade ring with a gate gap and two barricades")
	var toward_town := crow.global_transform.basis * Vector3.FORWARD
	check(toward_town.normalized().dot(-crow.position.normalized()) > 0.99, "the gate faces town")
	var nearest_wall := INF
	for wall: Node3D in props(crow, "palisade"):
		nearest_wall = minf(nearest_wall, (wall.global_position - crow.position).normalized().dot(-crow.position.normalized()))
	check(nearest_wall < 0.99, "no wall stands in the gap")
	check(crow.get_node_or_null("Flame") != null and crow.get_node_or_null("FireLight") != null, "the fire burns")
	var banner: Node3D = props(crow, "banner")[0]
	var tinted := false
	for mesh: MeshInstance3D in banner.find_children("*", "MeshInstance3D", true, false):
		for c in mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
			for want: Color in [Camps.BANNER_COLOURS[0], Camps.BANNER_COLOURS[0].srgb_to_linear()]:
				if Vector3(c.r, c.g, c.b).distance_to(Vector3(want.r, want.g, want.b)) < 0.02:
					tinted = true
	check(tinted, "the banner wears the camp's colour")
	app.module_manager.event_bus.publish("combat.ready", {"op": "ready", "camps": [{"id": "crows_rest", "name": "Crow's Rest", "p": [215.0, -215.0]}]})
	check(camps.drawn.size() == 2 and camps.drawn["crows_rest"] == crow, "a second ready draws nothing twice")
	check(app.module_manager.disable("camps"), "camps switches off")
	await process_frame
	check(camps.drawn.is_empty() and not is_instance_valid(crow), "switched off, the camps are gone")
	app.queue_free()
	await process_frame
	print("camps client test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
