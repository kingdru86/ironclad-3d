extends SceneTree
## The performance guard raises the LOD threshold when the frame rate is low, lowers it when
## there is headroom (never below the device's limit), leaves it alone in between, hides and
## restores only the nodes it changed, and puts everything back on shutdown.

const Guard = preload("res://modules/performance-guard/fps-guard/mobile_fps_guard.gd")
const LodBuilder = preload("res://modules/performance-guard/lod-tools/lod_builder.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	call_deferred("verify")


func verify() -> void:
	var cap_before := Engine.max_fps
	var guard = Guard.new()
	root.add_child(guard)
	await process_frame
	check(guard.is_active, "the guard starts")
	check(Engine.max_fps == 0, "the frame cap is lifted while it runs")
	var hidden_node := Node3D.new()
	hidden_node.add_to_group(guard.non_essential_group)
	root.add_child(hidden_node)
	var own_hidden := Node3D.new()
	own_hidden.visible = false
	own_hidden.add_to_group(guard.non_essential_group)
	root.add_child(own_hidden)
	var tiers := []
	guard.quality_tier_changed.connect(func(tier, _value): tiers.append(tier))
	guard.min_allowed_threshold = guard.high_lod_threshold
	guard._set_threshold(1.0)

	check(guard.profile_for(2048, 6, "Apple A11 GPU", true) == "LOW", "an iPhone 8 is a legacy phone")
	check(guard.profile_for(5600, 8, "Adreno (TM) 640", true) == "MID", "a Galaxy S10 is mid range")
	check(guard.profile_for(7400, 8, "Adreno (TM) 740", true) == "ULTRA", "an 8 GB Galaxy S23+ (about 7.4 GB reported) is ultra")
	check(guard.profile_for(3000, 8, "Mali-G52", true) == "LOW", "a low-end GPU is a legacy phone")
	check(guard.profile_for(8000, 8, "Apple M1", true) == "ULTRA", "a high-memory tablet scales up")
	check(guard.profile_for(16000, 4, "NVIDIA", false) == "ULTRA", "a PC with 4 cores scales up")
	check(guard.profile_for(16000, 4, "Adreno", true) == "MID", "a phone needs 6 cores for ultra")
	check(guard.profile_for(3000, 8, "NVIDIA", false) == "LOW", "a PC with little memory stays low")
	check(guard.profile_for(-1, 8, "unknown", true) == "MID", "unknown memory is mid range")
	guard.apply_profile("LOW")
	check(guard.current_threshold == 2.5 and guard.min_allowed_threshold == guard.balanced_lod_threshold, "LOW starts coarse and stops at balanced")
	guard.apply_profile("ULTRA")
	check(guard.current_threshold == guard.high_lod_threshold and guard.min_allowed_threshold == guard.ultra_lod_threshold, "ULTRA starts at high detail and may reach ultra")
	var before: float = guard.current_threshold
	guard.react_to_fps(40.0)
	check(guard.current_threshold == before, "between the floor and the target nothing changes")
	guard.react_to_fps(0.0)
	check(guard.current_threshold == before, "a zero reading is ignored")
	guard.react_to_fps(20.0)
	check(guard.current_threshold > before, "a low frame rate raises the threshold")
	for _i in 20:
		guard.react_to_fps(10.0)
	check(is_equal_approx(guard.current_threshold, guard.max_lod_threshold), "the threshold stops at the maximum")
	check(guard.current_tier == "SAFETY_FLOOR" and "SAFETY_FLOOR" in tiers, "the safety floor tier is reported")
	check(not hidden_node.visible, "non-essential nodes are hidden at the safety floor")
	for _i in 100:
		guard.react_to_fps(60.0)
	check(is_equal_approx(guard.current_threshold, guard.min_allowed_threshold), "recovery stops at the device's limit")
	check(hidden_node.visible, "hidden nodes come back when quality recovers")
	check(not own_hidden.visible, "a node hidden by something else is left hidden")

	var hero := MeshInstance3D.new()
	hero.add_to_group(guard.hero_group)
	root.add_child(hero)
	guard._apply_hero_bias()
	check(is_equal_approx(hero.lod_bias, guard.hero_lod_bias), "hero meshes get the finer LOD bias")
	# Stand-in for a modern renderer: the GPU settings are applied and undone.
	guard._previous_viewport = {"occlusion": false, "msaa": 0, "mode": 0, "scale": 1.0}
	guard.current_tier = "SAFETY_FLOOR"
	guard._apply_resolution()
	check(is_equal_approx(root.scaling_3d_scale, guard.safety_resolution_scale), "the safety floor lowers the 3D resolution")
	check(root.scaling_3d_mode != 0 and root.msaa_3d == Viewport.MSAA_DISABLED, "an upscaler is used and MSAA is off")
	guard.current_tier = "BALANCED"
	guard._apply_resolution()
	check(is_equal_approx(root.scaling_3d_scale, 1.0) and root.scaling_3d_mode == 0, "leaving the safety floor restores full resolution")
	guard.is_uhd_display = true
	guard.hardware_profile = "MID"
	check(is_equal_approx(guard.render_scale(), guard.uhd_other_scale), "a UHD screen scales a mid-range device down")
	guard.hardware_profile = "ULTRA"
	check(is_equal_approx(guard.render_scale(), guard.uhd_ultra_scale), "a UHD screen scales an ultra device less")
	guard.is_uhd_display = false
	guard._previous_viewport = {}
	check(guard.upscaler_mode(false, false, false, false) == -1, "no RenderingDevice means no upscaler")
	check(guard.upscaler_mode(true, false, false, false) == Viewport.SCALING_3D_MODE_FSR2, "a modern PC GPU uses FSR 2")
	check(guard.upscaler_mode(true, true, false, false) == Viewport.SCALING_3D_MODE_FSR, "a phone uses FSR 1")
	check(guard.upscaler_mode(true, true, true, false) == Viewport.SCALING_3D_MODE_METALFX_SPATIAL, "an Apple device uses MetalFX")
	check(not guard.gpu_accelerated, "the headless test renderer has no RenderingDevice")
	var before_pressure: float = guard.current_threshold
	guard.react_to_fps(60.0, true)
	check(guard.current_threshold > before_pressure, "memory pressure raises the threshold even at a high frame rate")
	for _i in 20:
		guard.react_to_fps(10.0)
	guard.shutdown()
	check(is_equal_approx(hero.lod_bias, 1.0), "shutdown restores the hero LOD bias")
	check(hidden_node.visible and not own_hidden.visible, "shutdown restores only what the guard hid")
	check(Engine.max_fps == cap_before, "shutdown restores the frame cap")
	check(root.mesh_lod_threshold == 1.0, "shutdown restores the LOD threshold")
	var primitive := SphereMesh.new()
	primitive.radial_segments = 64
	primitive.rings = 32
	var dense := ArrayMesh.new()
	dense.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, primitive.get_mesh_arrays())
	var importer = LodBuilder.build(dense)
	check(importer != null and LodBuilder.lod_count(importer, 0) > 1, "a dense mesh gets several LOD levels")
	check(LodBuilder.triangle_count(importer.get_mesh()) == LodBuilder.triangle_count(dense), "the full-detail mesh is unchanged")
	check(LodBuilder.build(ArrayMesh.new()) == null, "an empty mesh is refused")
	var instance := MeshInstance3D.new()
	instance.mesh = dense
	check(LodBuilder.apply_to(instance) and instance.mesh != dense, "apply_to swaps in the LOD mesh")
	print("Performance guard: %d failures" % failures)
	quit(1 if failures > 0 else 0)
