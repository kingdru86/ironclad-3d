# performance-guard family (client)

A parent module with four parts, following `docs/MODULE-DESIGN.md`. With every part on, the game
behaves exactly as the single module did before the split.

| Module | Folder | What it does | Without it |
|---|---|---|---|
| `performance-guard` (parent) | `./` | Saves the graphics choices (`user://graphics.cfg`), reads the device profile (LOW, MID, ULTRA), shows the FPS counter, owns the Graphics section of Settings (title and Show FPS) | The whole family is off; the game renders as it would with no module |
| `performance-graphics-presets` | `graphics-presets/` | Battery saver, Low, Medium, High, Ultra; the preset list and the frame cap, resolution, shadow and anti-aliasing controls | No fixed presets; saved fixed values are kept but not applied |
| `performance-fps-guard` | `fps-guard/` | The Auto preset: the MobileFPSGuard node that adjusts detail while playing | No Auto preset |
| `performance-lod-tools` | `lod-tools/` | Builds lower-detail versions of meshes made in code, through the hub's `build_lods()` | Those meshes keep one full-detail version |
| `performance-battle-test` | `battle-test/` | The battle test button and the benchmark | No button |

## How the parts plug in

The parent publishes itself as Engine metadata `performance_hub` while it runs. Each part calls
`register(id, self)` on it when enabled and `unregister(id)` when disabled, and offers any of these
optional methods (the hub skips a part without one):

- `performance_apply(settings, app)`: apply the current choices to the game
- `performance_presets() -> Array`: preset ids the part can run
- `performance_preset_chosen(settings, id)`: fill in a chosen preset's values
- `performance_page_controls(page)` and `performance_page_actions(page)`: add to the Graphics section
- `performance_build_lods(instance) -> bool`: give a mesh lower-detail versions

Parts never call each other. The battle test asks the hub which presets exist and asks it to build
LODs, so it runs only the modes that are switched on, and builds its meshes without LODs when
lod-tools is off. Each part undoes its own changes when switched off. The guard restores the frame
cap, the LOD threshold and the nodes it changed. The presets part restores the frame cap,
resolution and anti-aliasing.

Unchanged by the split: the save file and its keys, the UI slot `settings.graphics`, and the node
groups `graphics_sun`, `fps_guard_non_essential`, `fps_guard_particles` and `fps_guard_hero`.

## Tests

- `tests/performance_family_test.gd`: the parent alone, each part with only the parent, a part
  without its parent, the module manager's start and stop order.
- `tests/performance_guard_test.gd`: the guard and the LOD builder.
- `tests/graphics_settings_test.gd`: stored values, presets and the Graphics section.
- `tests/battle_benchmark_test.gd`: the benchmark's bookkeeping.
