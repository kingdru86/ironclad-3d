# Combat: Danger (`combat-danger` 0.1.0)

The farther from Foundry City a monster lives, the stronger it is, like rising danger zones.
Each time a monster (re)spawns, the distance from the town centre to its home gives it extra
levels: none within `calm_m` (60 m), then one more every `metres_per_level` (25 m), up to
`max_level` (120) in all.

Every extra level adds 12% of the monster's own life, 8% of its damage and 6% of its armor and
resistance (`life_per_level`, `damage_per_level`, `defence_per_level`). Because progression and
loot read the level, farther monsters also give more XP and gold. With the default groups:

| Distance from town | Extra levels | Life | Damage |
| --- | --- | --- | --- |
| 100–120 m | 2–3 | x1.3 | x1.2 |
| 165 m | 5 | x1.6 | x1.4 |
| 225 m | 7 | x1.8 | x1.6 |
| camps, 240–305 m | 8–10 | x2.0–2.2 | x1.6–1.8 |

The town guards (inside 60 m) gain nothing. A monster is scaled once per spawn, never twice.
Uses the combat hook `combat_mob_spawned`. Stores nothing; switched off, every monster is as its
kind says. Tests: `tests/camps_test.gd`.
