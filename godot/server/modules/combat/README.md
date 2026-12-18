# combat (server)

Server-authoritative PvE combat for the 3D client, built as a parent module with plug-in
sub-modules (docs/MODULE-DESIGN.md). The parent `combat` owns wilderness monsters, player
attacks, damage, death, respawn and regeneration, and works alone. Uses the core realtime channel (`core.realtime`, channel
`combat`) and requires the `world-network` module, whose `world.players` service supplies
player positions and sends players home. Client side: `godot/next/modules/combat/README.md`.

- Parts, each its own module with its own folder, manifest and switch, requiring `combat`
  and plugging in through the `combat.core` service (hooks are listed at the top of
  `server.gd`):

  | Module | Folder | Does | Switched off |
  |---|---|---|---|
  | `combat-classes` | `classes/` | the six master-plan class stat blocks; unknown classes fight as Warriors | every player is a "Fighter" with the parent's fallback block |
  | `combat-critical` | `critical/` | critical strikes (chance capped at 75%, 1.5x damage) | no hit is critical |
  | `combat-attack-speed` | `attack-speed/` | each fighter's swing interval and `grace_ms` (100) | everyone swings every `base_swing_seconds`, no grace |
  | `combat-progression` | `progression/` | XP, levels, kill rewards, saving | everyone is level 1; ready reports xp 0, next 0 |

  Message shapes on the `combat` channel are the same with any part missing.
- Parent rules (`rules.gd`): armor/resistance mitigation, dodge, level scaling and monster
  definitions, adapted from `docs/design-reference/BALANCE.md`. Every landed hit deals at least 1.
- Settings (manifest defaults, override with `MODULE_CONFIG`): `safe_center`,
  `safe_half_extent`, `range_slack_m`, `respawn_seconds`, `regen_delay`,
  `regen_per_second`, `interest_radius`, `snapshot_hz`, `base_swing_seconds`, `monsters` (kind definitions) and
  `spawns` (groups of monsters on a circle). The defaults are a training yard
  in the client's town plaza until the wilderness terrain exists: the south-west of the
  plaza around the spawn is safe (`safe_center` [-6, 6], half extent 9 m), two Scrap Raiders
  stand in the north-east corner and two Rust Hounds in the north-west, with short aggro
  and leash ranges. For the planned map, set a 400 m safe Foundry City (`safe_center`
  [0, 0], `safe_half_extent` 200) and move `spawns` out to the wilderness.
- Progression (`combat-progression`, settings `xp_base`, `xp_exponent`, `kill_xp_share`,
  `save_seconds` on that module): kills give XP to everyone who damaged the monster, split by damage, using
  the BALANCE.md reward fraction and enemy tiers (monster `tier`) scaled by
  `kill_xp_share`. Level cap 140; costs from level 70 grow 6% per level. Levels 1-69 use
  `xp_base * level ^ xp_exponent`, a stand-in until the pinned template table is
  imported. A level-up rescales class stats and refills life. Level and XP are saved per
  character in the parent's documents (namespace `combat`, as before the split), every
  `save_seconds`, on leaving and when combat stops. Overrides of these four settings now go
  under `combat-progression` in `MODULE_CONFIG`; left under `combat` they stop it starting.
- Not yet: saved life (a rejoin starts at full life), credits, loot, rebirth, abilities,
  monster pathing (they move in straight lines) and PvP.
- Data: one document per character (`level`, `xp`), keyed by the world character key.
- Tests: `godot/server/tests/combat_test.gd` (rules and timing with stand-in services, the
  parent alone, each part alone, a sibling missing and a part switched off while running) and
  the combat section of `godot/server/tests/world_network_test.gd` (real UDP).

## Carrion 0.1.1

Each northwest hound slot rolls alternate species carrion independently at startup and respawn (chance 0.25). Set chance to 0 for hounds only or 1 for Carrion only. Omit alternate and chance for fixed groups. The server locks the strike direction, advances the jump between 310 and 958 ms, checks range and facing at impact, and sends animation timing in snapshots. Players can evade during windup. Leap cooldown is 5.5 seconds. Tests live in tests/combat_test.gd.
