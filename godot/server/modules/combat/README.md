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
  `spawns` (groups of monsters on a circle). Foundry West uses a 200 m safe half-extent
  centered on [0, 0]. Custom worlds should supply their own safe area and spawns.
  Existing MODULE_CONFIG overrides take precedence. For the legacy training map,
  restore the plaza layout documented in the combat test fixture.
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

## 0.1.2 • West road encounters

The default roster includes two walking zombies, a raider, two hound/Carrion
slots, and 14 infected animal slots outside Foundry City. Starting at X -235
on Z 0, travel west to see a walker, then an infected stalker at -259 and a
bird at -286. Life, aggro, leash, physical attacks, XP and respawn are handled
by the same authoritative combat rules. Bird altitude and dives are cosmetic.
Movement remains straight-line. There is no infection or conversion of live animals.

Each spawn may define a nonempty variants object mapping stable IDs to display
names. IDs must be identifiers of up to 48 characters, distinct from base kinds.
Use at most 128 variants per group. Each inherits the group's kind stats.
The server uniformly draws one variant on placement and after each death,
so the same animal can roll again. Omit variants for fixed or alternate spawns.
To remove the infected pack, override spawns without its groups and restart.
No database changes. Tests cover malformed pools, all 66 IDs, combat, respawn,
and matching snapshots on two loopback peers.

### Appearance replication

Each infected spawn slot cycles eight cosmetic looks independently per species. Walker and Carrion use the same scheme. The optional snapshot integer `look` (0–7) stays constant through reconnects for the lifetime of that spawn. A server restart recreates the encounter counters. No client input, database migrations or changes to stats, hit detection or rewards are involved.
