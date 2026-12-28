# Performance guard 1.1.0

Keeps the game playable on every device and gives players the Graphics settings.

## What it does
- **Presets:** Auto, Battery saver, Low, Medium, High, Ultra. Each fixed preset sets the frame
  cap, 3D resolution, shadows, anti-aliasing and **World detail**; any of them can then be changed
  one by one (the preset shows as Custom).
- **Auto:** the guard watches the frame rate and free memory and raises or lowers mesh detail,
  resolution and the world detail level as needed (its quality tiers ULTRA, HIGH, BALANCED and
  SAFETY_FLOOR give world detail High, High, Medium and Low).
- **World detail** (Very low, Low, Medium, High): shared with world modules through the
  "graphics_detail" contract below. Use Low or Very low on low-end laptops and older phones.
- Optional FPS counter and a one-minute battle test.

## The "graphics_detail" contract
`world_detail.gd` keeps the level in the engine metadata `"graphics_detail"` (0 to 3) and calls
`set_graphics_detail(level)` on every node in the scene group `"graphics_detail"` when it changes.
A listener reads the metadata in `_ready` (High when absent) and joins the group. No listener
needs this module's files; with the module off the metadata is removed and listeners are told High.

## Saving
`user://graphics.cfg` on the device. Every value is checked when loaded; anything unknown or out
of range falls back to the default.

## Switching off
Stops the guard, removes the counter, restores the frame cap, resolution and anti-aliasing it
changed, and puts the world back to full detail.

## Tests
`tests/graphics_settings_test.gd`, `tests/battle_benchmark_test.gd`, and the detail checks in
`modules/foundry-west/test.gd`.
