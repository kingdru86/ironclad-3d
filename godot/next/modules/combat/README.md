# combat (client)

Draws the monsters the server's `combat` module reports near the player and lets the
player fight them. It rides on the `world-network` module's connection (`listen`/`send`
on channel `combat`) and shows nothing while the world is offline or the module is off.

- Controls: Tab picks the next monster (nearest first); F or 1 attacks the target, or the
  nearest monster within 30 m, and keeps swinging on the class interval; Esc stops. The
  ATTACK button does the same on touch screens.
- Shows: monster bodies by kind with name and life bar, a target frame, floating damage
  numbers (gold for critical hits, red for damage taken, "Dodge"), refusals ("Too far
  away", "No fighting inside Foundry City"), own life in the HP orb and character plate,
  and a respawn panel that stops movement while defeated. The safe zone is outlined on the
  ground in light blue. An XP bar runs along the top of the action bar; earned XP and
  level-ups float above the player, and the character plate shows the current level.
- The server decides every outcome; the client only checks range and the swing interval to
  avoid sending requests it knows would be refused.
- Test: `godot/next/tests/combat_client_test.gd`.

## Carrion 0.1.1

The 75-bone Carrion model faces +Z. Attack snapshots carry clip, serial, elapsed milliseconds, locked heading and prey focus. The client extracts root translation to prevent double movement. Gait cadence follows smoothed ground speed. The eye bones follow the target in skull space. Mesh and maps are imported locally from carrion.glb. Run tests/combat_client_test.gd after importing the project.

## Combat 0.1.2

The optional actor-motion module can animate the Raider, Hound and player figures. Combat supplies actor_visuals anchors and emits actor.action on the event bus for confirmed attacks, hurt reactions and the local player's defeat and recovery. Gameplay also works with the original figures.

## 0.1.3 • Optional monster visuals

An enabled client provider declaring monster_visuals can implement
monster_visual(kind: String, id: int) -> Node3D. Accept only known IDs and
return null to decline. The first returned node faces +Z. Combat owns it,
turns it, positions it on the terrain, and frees it on replacement or removal.
Optional bar_height metadata raises the UI. Optional drive(delta, speed)
receives visual speed in m/s. strike() plays on confirmed attacks, including
dodges. Neither method decides hits. Unknown kinds retain the placeholder.
The server needs no model files. Use a matching Foundry West map for the
shipped server positions.

### Carrion motion

Carrion uses the shared gait filter before root travel extraction. Its head tilts and one side bends less during locomotion. Actions retain their original timing. Local material overrides display the mesh's vertex colors. This change leaves server movement and damage timing unchanged.

### Replicated appearance

Optional snapshot field `look` selects one of eight presets. Older servers fall back to ID modulo eight. Rebuild on a kind or appearance change only. Providers can supplement monster_visual(code, id) with monster_appearance(code, id, look). Combat dresses Carrion directly and passes the walker and infected Rust Hound a dress_model callback for replacement rigs. No actor-motion dependency is required to load combat. Full skeletal damage requires the corresponding models.

The eight presets use vertex colors, UV-anchored relief and one shared noise tile. Pose scaling contracts damaged bone chains, including limbs, paws and armor pieces. The armored walker loses visor or armor parts in place of animal-specific details. Run `godot --headless --script tests/undead_appearance_test.gd` to verify all 24 rigged combinations during walking.

Carrion uses the elite profile from the shared mesh budget settings to bias native Godot screen-space LOD selection. This does not change its skeleton, authoritative stats or progression tier.

In 0.1.7 Carrion and the infected Rust Hound have localized chest, shoulder and hip volume changes under the decay layer and a finer coat. The decay callback returns the per-actor material. This leaves the walker and server combat geometry unchanged.
