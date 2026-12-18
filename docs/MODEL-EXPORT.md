# Exporting high-density models

The `performance-guard` module lets one model file serve phones, tablets and PCs: the full-detail mesh is used up close on strong devices and simpler versions (LODs) are used on weak ones or when the frame rate drops.

## Device classes
| Profile | Devices | Starts at | May reach |
|---|---|---|---|
| LOW | iPhone 8 and older, any phone with under 4.5 GB RAM or a low-end GPU | coarse (threshold 2.5) | balanced (1.25) |
| MID | Galaxy S10 class phones, most tablets | balanced (1.25) | high (0.65) |
| ULTRA | phones, tablets and PCs with about 8 GB of RAM or more (7 GB reported) (PCs need 4 cores, phones 6) | high (0.65) | ultra (0.25) |

The iPhone 8 and Galaxy S10 are the oldest phones the game targets. Thresholds are the supplied starting values and are untuned until tested on real devices.

## Steps
1. **Author at full detail** in Blender, for example 150k-250k triangles for the largest bosses, 20k-30k for players and enemies, 8k-12k for small animals.
2. **Export a .glb.** In Godot's Import dock keep **Generate LODs** on and turn on **Create Shadow Meshes** (Meshes section), then Reimport. Meshes built in code can use `lod_builder.gd` (`LodBuilder.apply_to(mesh_instance)`).
3. **Boss and hero meshes:** add the MeshInstance3D to the group `fps_guard_hero`. The guard sets its `lod_bias` to 0.7 (lower keeps more detail) and restores it when the module is turned off.
4. **Optional groups:** `fps_guard_non_essential` (Node3D hidden at the safety floor) and `fps_guard_particles` (GPUParticles3D cut to 45% at the safety floor).

## What LODs do and do not save
LODs reduce **drawing cost** (triangles processed per frame). They share the model's vertex data, so a phone still holds the whole 200k-triangle model in memory. A 250k-triangle boss is a real memory cost on a 2 GB iPhone 8. If that is a problem, ship a separate lower-poly model for the LOW profile; the guard exposes `hardware_profile` for choosing it.

## GPU features and display scaling
When the game runs on the Forward+ or Mobile renderer (a RenderingDevice exists) the guard:
- turns on occlusion culling;
- picks an upscaler: MetalFX spatial on Apple devices, FSR 2 on PCs and tablets with a modern GPU, FSR 1 on phones;
- renders below full resolution only when needed: at the safety floor (65%), and on UHD screens (long edge 2560 or more) at 85% for ULTRA and 75% for other devices. MSAA is used on ULTRA devices only at full resolution;
- uses adaptive V-Sync where the display supports it and ordinary V-Sync otherwise (works in every renderer).

Free memory is checked every half second. Below 900 MB the detail threshold only goes up, never down, until memory recovers. Free memory is not used to pick the starting profile, because a momentary dip would otherwise lock a strong device to low detail for the whole session.

The client project currently uses the **Compatibility** renderer, which has no RenderingDevice, so occlusion culling, upscaling and MSAA stay off there; LOD scaling, hero bias, memory pressure and V-Sync still work. Switching renderer changes how the whole game looks and runs on old phones and needs a test on real devices first. If FSR 2 is used, keep TAA off in Project Settings since FSR 2 does its own temporal anti-aliasing.

## Graphics settings for players
Settings > Graphics (from the `performance-guard` family, see its README) offers **Auto** (from `performance-fps-guard`: the guard adjusts detail while playing; the default for every new device) and **Battery saver, Low, Medium, High and Ultra** (from `performance-graphics-presets`). A preset sets the frame cap (30, 60, 90, 120 or none), the 3D resolution (50-100%), shadows (off, low, high) and anti-aliasing (off, FXAA, MSAA 2x, MSAA 4x); each can then be changed on its own and the page shows "Custom". There is also an FPS counter. Choices are saved on the device in `user://graphics.cfg`, and a hand-edited file cannot set an invalid value. The world's sun joins the group `graphics_sun` so the shadow setting reaches it; any other directional light that should follow the setting needs the same group.

| Preset | Frame cap | Resolution | Shadows | Anti-aliasing |
|---|---|---|---|---|
| Battery saver | 30 | 70% | off | off |
| Low | 60 | 75% | off | off |
| Medium | 60 | 90% | low | FXAA |
| High | 90 | 100% | high | MSAA 2x |
| Ultra | none | 100% | high | MSAA 4x |

## Battle test (measuring a device)
Settings > Graphics > RUN BATTLE TEST plays the same fight (a boss of about 130,000 triangles with particle bursts, 24 dense enemies, a shadowed sun, 40 props) in each mode for 8 seconds and shows a table: average FPS, 1% low and lowest FPS per mode. It restores your graphics choices afterwards and saves the table, with the device name, GPU and renderer, to `user://battle_test.txt` (on Android that is the app's private storage, so read it from the screen). The numbers only mean something on a real device with a real GPU: in a software renderer it runs at about 7 FPS.

## Background saving
When the app loses focus, is minimised or is paused by the phone, modules are ticked once a second instead of every frame, which lowers battery and data use for polling features such as notifications and messages.
