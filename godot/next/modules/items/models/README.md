# Held equipment

[Preview with the original sword](preview.png) · Each model is scaled separately in the image.

- **Right hand** — `bow.glb`, `crossbow.glb`, `staff.glb`, `wand.glb`, `axe.glb`, `mace.glb`, `dagger.glb`, `rapier.glb`, `claw.glb`, `greatsword.glb`, `greataxe.glb`, `warhammer.glb`, `glaive.glb`.
- **Left hand** — `shield.glb`, `orb.glb`, `tome.glb`, `quiver.glb`. The quiver hangs from its strap.

Like `sword.glb`, the models use metres, a grip at (0, 0, 0) and +Y along the handle. Both strings face the player on the +Z side of the right grip. Each new GLB has one material and one embedded 512×512 texture.

Left-hand attachment requires a rig with the `BladeL` grip bone.

The 17 models use vertex colors for albedo. Metal and non-metal surfaces share a material so Godot 4.7 imports the colors on both. The embedded map stores roughness in green and a metal mask in blue. Metal has 0.68 metallic and other surfaces have 0.

The greatsword, greataxe, warhammer and glaive have 12.5% less reach from the grip. Their handles stay centered at the same origin.

## Floating foci and remains

- `orb_float.glb` (a bare orb, pivot at its centre) and `tome_float.glb` (an open book, pivot at the
  middle of the spine, pages toward +Z) are what actor-motion floats above the open left palm; the
  plain `orb.glb` and `tome.glb` are used only when these are missing.
- `loot_sack.glb` marks a fallen player's remains (base centre on the ground).
