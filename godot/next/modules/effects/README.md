# Effects 0.3.0

Optional visual module: the effects drawn when a skill is used. Its client part (`provider.gd`)
listens for `combat.cast_seen`, which the combat module publishes when the server reports a cast
near the player ({"op": "cast", "id", "src", "dst", "level"}, sent to every player nearby), and adds
the effect for that skill and level to the world; the effect frees itself when it has faded. The
caster's own casts follow their character; other players' casts play where they stand. Older skills
borrow a newer one's effect (Shock Burst as Chain Lightning, Repair Pulse as Heal, Phase Drive as
Bloodlust). A new skill shows its effect as soon as its id matches a script or recipe here. Effects change nothing in play: no damage, no status,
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

## The other classes

Every other skill is a recipe played by `skill.gd`: `play(recipe, level, caster, target, targets)`,
with the caster's node, the main target's feet and every target's feet. A recipe is a list of parts
(slash, ring, zone, puffs, sparks, shell, beam, projectile, cone, dash, glyph, cracks, orbit, light),
each with its timing and settings. Any setting may be one value or five (one per level), and a
part with `from` appears only from that level on. Adding a skill means adding a recipe.

| Class | File | Skills |
|---|---|---|
| Warrior | `skills/warrior.gd` | Shield Bash, Iron Fortress, Roar of Defiance, Earthsplitter, Unstoppable Charge |
| Trojan | `skills/trojan.gd` | Twin Fang, Cyclone Blade, Spirit Leap, Bloodlust, Hercules Strike |
| Archer | `skills/archer.gd` | Piercing Shot, Scatter Volley, Windstep, Hawk's Eye, Rapid Barrage |
| Paladin | `skills/paladin.gd` | Radiant Slash, Sanctuary Aura, Blinding Judgment, Lay on Hands, Hammer of Dawn |
| Cleric | `skills/cleric.gd` | Heal, Tidal Wave, Soothing Mist, Purify, Spring of Life |

Each class has its own colour path over the five levels, and every skill lists its five level
names in `levels`. Effects show where things happen; the server still decides who is hit, healed,
moved or stunned.

## Files

- `vfx.gd`: the shared parts (level lookup, lightning ribbons, rings, shells, puffs, sparks, scorch,
  sun dim, camera shake).
- `thunder.gd`, `fireball.gd`, `frost_nova.gd`, `mana_shield.gd`, `chain_lightning.gd`: one Sorcerer
  skill each.
- `skill.gd`: plays a recipe. `skills/*.gd`: the recipes, one file per class.

Particles use their own puff shader: a standard material with vertex colours ignores their alpha on
the Compatibility renderer, so particles not yet born would show as black.
