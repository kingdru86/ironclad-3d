# Exporting high-density models

The `performance-guard` module lets one model file serve phones, tablets and PCs: the full-detail mesh is used up close on strong devices and simpler versions (LODs) are used on weak ones or when the frame rate drops.

## Device classes
| Profile | Devices | Starts at | May reach |
|---|---|---|---|
| LOW | iPhone 8 and older, any phone with under 4.5 GB RAM or a low-end GPU | coarse (threshold 2.5) | balanced (1.25) |
| MID | Galaxy S10 class phones, most tablets | balanced (1.25) | high (0.65) |
| ULTRA | tablets and PCs with 7.5 GB+ RAM (PCs need 4 cores, phones 6) | high (0.65) | ultra (0.25) |

The iPhone 8 and Galaxy S10 are the oldest phones the game targets. Thresholds are the supplied starting values and are untuned until tested on real devices.

## Steps
1. **Author at full detail** in Blender, for example 150k-250k triangles for the largest bosses, 20k-30k for players and enemies, 8k-12k for small animals.
2. **Export a .glb.** In Godot's Import dock keep **Generate LODs** on and turn on **Create Shadow Meshes** (Meshes section), then Reimport. Meshes built in code can use `lod_builder.gd` (`LodBuilder.apply_to(mesh_instance)`).
3. **Boss and hero meshes:** add the MeshInstance3D to the group `fps_guard_hero`. The guard sets its `lod_bias` to 0.7 (lower keeps more detail) and restores it when the module is turned off.
4. **Optional groups:** `fps_guard_non_essential` (Node3D hidden at the safety floor) and `fps_guard_particles` (GPUParticles3D cut to 45% at the safety floor).

## What LODs do and do not save
LODs reduce **drawing cost** (triangles processed per frame). They share the model's vertex data, so a phone still holds the whole 200k-triangle model in memory. A 250k-triangle boss is a real memory cost on a 2 GB iPhone 8. If that is a problem, ship a separate lower-poly model for the LOW profile; the guard exposes `hardware_profile` for choosing it.

## GPU features
When the game runs on the Forward+ or Mobile renderer (a RenderingDevice exists) the guard turns on occlusion culling, MSAA on ULTRA devices and drops the 3D resolution with FSR upscaling at the safety floor. The client project currently uses the **Compatibility** renderer, which has none of these, so they stay off until the renderer is changed in Project Settings. That switch changes how the whole game looks and runs on old phones, so it needs a test on real devices first.
