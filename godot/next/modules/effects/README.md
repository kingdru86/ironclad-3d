# Effects 0.1.0

Optional visual module: the effects drawn when a skill is used. It is a library with no entrypoint
of its own: a skill module adds one of these nodes to the world when the server confirms the skill,
and the node frees itself when it has faded. Effects change nothing in play: no damage, no status,
no collision. Without this module skills still work; they just show nothing. Every part is drawn
from code and shaders, so the module carries no art. No server part, persistence or migrations.

Every skill has five levels. Each script's `LEVELS` table holds one row of settings per level, so a
level is tuned there without touching the code, and a new skill is a new script that extends
`vfx.gd`. Effects stay readable at noon: glows are drawn solid as well as additive, and the strongest
levels dim the sun briefly and shake the camera (through its offsets, so a follow camera still
works). Several effects can dim the same sun or shake the same camera at once; when the last one
ends both are back as they were.

## Sorcerer

| Skill | Call | Levels |
|---|---|---|
| Thunder | `strike(at, level)`, `at` the target's feet | Spark, Surge, Storm, Tempest, Wrath |
| Fireball | `cast(from, to, level)`, the caster's hand to the target's chest | Ember, Blaze, Inferno, Azure, Sunfire |
| Frost Nova | `cast(at, level)`, the caster's feet | Chill, Frostbite, Glacier, Permafrost, Absolute Zero |
| Mana Shield | `cast(holder, level, seconds)`, then `hit(from)` per blow and `shatter()` when it breaks | Ward, Aegis, Bastion, Sanctum, Eternal Ward |
| Chain Lightning | `cast(from, targets, level)`, the hand then each target's chest in order | Jolt, Arc, Fork, Conduit, Overload |

Each takes an optional last `tint` to override the level's colour. Chain Lightning draws as many
targets as the level reaches (2, 3, 3, 4, 5); the server picks them.

## Files

- `vfx.gd`: the shared parts (level lookup, lightning ribbons, rings, shells, puffs, sparks, scorch,
  sun dim, camera shake).
- `thunder.gd`, `fireball.gd`, `frost_nova.gd`, `mana_shield.gd`, `chain_lightning.gd`: one skill each.

Particles use their own puff shader: a standard material with vertex colours ignores their alpha on
the Compatibility renderer, so particles not yet born would show as black.
