# combat (server)

Server-authoritative PvE combat for the 3D client: wilderness monsters, player attacks,
damage, death and respawn. Uses the core realtime channel (`core.realtime`, channel
`combat`) and requires the `world-network` module, whose `world.players` service supplies
player positions and sends players home. Client side: `godot/next/modules/combat/README.md`.

- Rules (`rules.gd`): the six master-plan classes (Warrior, Trojan, Archer, Mage, Paladin,
  Assassin) and the armor/resistance, critical and dodge formulas adapted from
  `docs/design-reference/BALANCE.md`. Unknown classes fight as Warriors.
- Settings (manifest defaults, override with `MODULE_CONFIG`): `safe_center`,
  `safe_half_extent`, `range_slack_m`, `respawn_seconds`, `regen_delay`,
  `regen_per_second`, `interest_radius`, `snapshot_hz`, `monsters` (kind definitions) and
  `spawns` (groups of monsters on a circle). The defaults are a training yard
  in the client's town plaza until the wilderness terrain exists: the south-west of the
  plaza around the spawn is safe (`safe_center` [-6, 6], half extent 9 m), two Scrap Raiders
  stand in the north-east corner and two Rust Hounds in the north-west, with short aggro
  and leash ranges. For the planned map, set a 400 m safe Foundry City (`safe_center`
  [0, 0], `safe_half_extent` 200) and move `spawns` out to the wilderness.
- Progression: kills give XP to everyone who damaged the monster, split by damage, using
  the BALANCE.md reward fraction and enemy tiers (monster `tier`) scaled by
  `kill_xp_share`. Level cap 140; costs from level 70 grow 6% per level. Levels 1-69 use
  `xp_base * level ^ xp_exponent`, a stand-in until the pinned template table is
  imported. A level-up rescales class stats and refills life. Level and XP are saved per
  character in the module's documents (`save_seconds`, and on leaving).
- Not yet: saved life (a rejoin starts at full life), credits, loot, rebirth, abilities,
  monster pathing (they move in straight lines) and PvP.
- Data: one document per character (`level`, `xp`), keyed by the world character key.
- Tests: `godot/server/tests/combat_test.gd` (rules and timing with stand-in services) and
  the combat section of `godot/server/tests/world_network_test.gd` (real UDP).

## Carrion 0.1.1

Each northwest hound slot rolls alternate species carrion independently at startup and respawn (chance 0.25). Set chance to 0 for hounds only or 1 for Carrion only. Omit alternate and chance for fixed groups. The server locks the strike direction, advances the jump between 310 and 958 ms, checks range and facing at impact, and sends animation timing in snapshots. Players can evade during windup. Leap cooldown is 5.5 seconds. Tests live in tests/combat_test.gd.
