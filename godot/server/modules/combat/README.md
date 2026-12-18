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
- Not yet: saved life (a rejoin starts at full life), experience, loot, abilities,
  monster pathing (they move in straight lines) and PvP.
- Data: none stored.
- Tests: `godot/server/tests/combat_test.gd` (rules and timing with stand-in services) and
  the combat section of `godot/server/tests/world_network_test.gd` (real UDP).
