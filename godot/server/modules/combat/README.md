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
  | `combat-classes` | `classes/` | the six class stat blocks (Warrior, Trojan, Archer, Sorcerer, Paladin, Cleric); unknown classes fight as Warriors | every player is a "Fighter" with the parent's fallback block |
  | `combat-critical` | `critical/` | critical strikes (chance capped at 75%, 1.5x damage) | no hit is critical |
  | `combat-attack-speed` | `attack-speed/` | each fighter's swing interval and `grace_ms` (100) | everyone swings every `base_swing_seconds`, no grace |
  | `combat-progression` | `progression/` | XP, levels, kill rewards, saving | everyone is level 1; ready reports xp 0, next 0 |
| `combat-attributes` | `attributes/` | Strength, Intelligence, Willpower, Dexterity with the original design numbers: 10 each, plus the class profile once per ten levels, plus `bonus_attributes` from gear or buffs. Strength +4 armor, Intelligence +4 resistance rating (every type), Willpower +0.2 energy/s, +1% healing, +2% overpower power, Dexterity +0.2% crit, +0.15% dodge; the class profile sets life, armor, crit and damage percentages and the primary attribute adds 1% damage a point | stats are the class block alone |
| `combat-damage` | `damage/` | the original hit rules beyond a roll and a crit: overpower (3% chance, adds 4% of max life x power), vulnerable (x1.2, gear can raise it), per-type `power`, the lucky roll (10% x (1 + Lucky Hit bonus), flagged for effects), and flat `fire_damage`, `cold_damage`, `lightning_damage`, `poison_damage` and `shadow_damage` added to each landed hit, mitigated as their own type and raised by that type's power | a hit is the roll, mitigation and any critical |
| `combat-defense` | `defense/` | the original layered defense: armor min(85%, armor/(armor+600+level x 10)) against every type, resistance min(70%, rating/(rating+500+level x 5)) per type, other reduction up to 75%, multiplied together; block (up to 50%, cuts a hit 35%); toughness | the parent's simple formula (armor for physical, resistance for the rest), no blocking |
| `combat-vitality` | `vitality/` | `life_on_hit` and Lucky Repair (1.5% of max life per lucky hit), both times `heal`; `lifesteal` (up to 30% of damage dealt); `life_on_kill` for the player who last hurt the monster; `use_heal_potion` (60 life now, 0.4 a second for 10s) for an inventory to call | a hit heals nobody |
| `combat-shields` | `shields/` | Barrier (soaks first, fades 10% of max life a second) and Fortify (soaks next, never above max life, cuts damage 10% while at least current life); `grant_barrier` and `grant_fortify` for skills and gear | all damage goes to life |
| `combat-energy` | `energy/` | Energy, the resource: maximum 100 (`energy`), regeneration 20 a second (`regen`, plus Willpower) times (1 + `resource_generation`), each swing costs `energy_cost` (default 8) less `cost_reduction` (up to 50%, never under 1); too little Energy refuses the swing ("energy"); the Mana Potion restores 60 Energy now and 0.4 a second for 10s (`use_mana_potion`, for an inventory to call) | swings are free |
| `combat-statuses` | `statuses/` | the seven original statuses as timed rows on a player's stats or a monster's own copy of its kind: vulnerable 3s (+20% taken), burning 4s and poisoned 5s (damage over time, unmitigated, credited to the source), chilled 3s (monsters x0.75 speed), shocked 3s (damage dealt x0.85), corrupted 4s (-35% healing: heals are cut to 65%), staggered 1.25s (monsters stand still); `apply`, `purge`, `purge_control` | nothing is afflicted |
| `combat-skills` | `skills/` | Shock Burst (12s, lightning, damage x (0.65 + 0.006 per Intelligence), shocks and exposes), Repair Pulse (12s, heals 12% + 0.15% per Willpower of max life, purges one status) and Phase Drive (10s; 4s of purged control, +0.2% dodge per Dexterity up to 18%, speed x1.25), sent as `{"op":"skill","id":...,"target":...}`; cooldown and cost reduction cap at 50%; passives Assault Calibration (+8% damage), Reactive Armor (armor x1.12, +5% reduction) and Evasion Matrix (+6% dodge, speed x1.06). Energy costs 25/30/20 are this port's own numbers | there are no skills or passives |
| `combat-tiers` | `tiers/` | enemy tiers with the original multipliers: elite life x1.45, damage x1.12 and an 18% shield; enhanced x1.65 / x1.18 and a shock nova every 8s; boss x2.5 / x1.25, fire, burning, three phases (nova at 66% and 33% life); uber x3.7 / x1.38, shadow, corrupted; world x5.2 / x1.48, lightning, shocked. Three boss kinds (Forge Warden, Null Reaper, Storm Colossus) are defined but not placed; put them in `spawns` to use them. Phase, nova and status amounts and the bosses' base stats are this port's own numbers | every monster is as configured |
| `combat-thorns` | `thorns/` | `thorns` damage reflected on each landed monster hit, reduced by the monster's physical protection, credited to the player (so XP is shared), through any monster shield; can kill; a hit that kills the player reflects nothing | being hit hurts nobody back |
| `combat-rebirth` | `rebirth/` | rebirth at level 120 back to level 15 and stat points (10 per rebirth) spent permanently on the four attributes through `bonus_attributes`; saved per character | nothing can be spent or reborn |

  Message shapes on the `combat` channel are the same with any part missing. Stat rows are
  plain numbers on a stat block, read by whichever part owns them: `crit_damage` (1.0 to 5.0,
  read by combat-critical, default 1.5), `overpower`, `overpower_power`, `vulnerable`, `vulnerable_multiplier`, `power`
  and `lucky_hit_bonus` (combat-damage), `resist_rating`, `damage_reduction` and `block_chance` (combat-defense), `heal`, `life_on_hit` and `lifesteal` (combat-vitality), and `life_regen` (flat life per second out of combat, read by the parent). A part adds to a player's finished block
  through the `combat_stats` hook, so class, level, attributes, gear and buffs all add into one
  number. Damage types are physical, magic and the five realms (fire, cold, lightning, poison, shadow). The parent alone reduces physical by armor and the rest by resistance; combat-defense makes armor cover every type and resistance a per-type rating.
- Parent rules (`rules.gd`): armor/resistance mitigation, dodge, level scaling and monster
  definitions, adapted from `docs/design-reference/BALANCE.md`. Every landed hit deals at least 1.
- Settings (manifest defaults, override with `MODULE_CONFIG`): `safe_center`,
  `safe_half_extent`, `range_slack_m`, `respawn_seconds`, `regen_delay`,
  `regen_per_second`, `interest_radius`, `snapshot_hz`, `base_swing_seconds`, `monsters` (kind definitions) and
  `spawns` (groups of monsters on a circle). The defaults are a training yard
  in the client's town plaza until the wilderness terrain exists: the south-west of the
  plaza around the spawn is safe (`safe_center` [-6, 6], half extent 9 m), two Scrap Raiders
  stand in the north-east corner and two Rust Hounds in the north-west, with short aggro
  and leash ranges. For the planned map, set a 280 m safe Foundry City (`safe_center`
  [0, 0], `safe_half_extent` 140) and move `spawns` out to the wilderness.
- Progression (`combat-progression`, settings `xp_base`, `xp_exponent`, `kill_xp_share`,
  `save_seconds` on that module): kills give XP to everyone who damaged the monster, split by damage, using
  the BALANCE.md reward fraction and enemy tiers (monster `tier`) scaled by
  `kill_xp_share`, then by the player's `xp_rate` when a `game.rates` service (game versions)
  is running. Level cap 140; costs from level 70 grow 6% per level. Levels 1-69 use
  `xp_base * level ^ xp_exponent`, a stand-in until the pinned template table is
  imported. A level-up rescales class stats and refills life. Level and XP are saved per
  character in the parent's documents (namespace `combat`, as before the split), every
  `save_seconds`, on leaving and when combat stops. Overrides of these four settings now go
  under `combat-progression` in `MODULE_CONFIG`; left under `combat` they stop it starting.
- Not built yet (they need skills or abilities to have any effect): mana and the other class
  resources, more lucky hit effects (only life on lucky hit exists), vulnerable sources (nothing
  applies it yet), movement speed, and telling clients their Barrier and Fortify amounts. Nothing
  grants Barrier or Fortify yet. Gear and buffs do not exist yet, so
  nothing sets `bonus_attributes`, `power` or `resist`; the Attribute numbers are first-pass and
  need balance review.
- Not yet: saved life (a rejoin starts at full life), credits, loot, rebirth, abilities,
  monster pathing (they move in straight lines) and PvP.
- Data: one document per character (`level`, `xp`), keyed by the world character key.
- Tests: `godot/server/tests/combat_test.gd` (rules and timing with stand-in services, the
  parent alone, each part alone, a sibling missing and a part switched off while running) and
  the combat section of `godot/server/tests/world_network_test.gd` (real UDP).

## Carrion 0.1.1

Each northwest hound slot rolls alternate species carrion independently at startup and respawn (chance 0.25). Set chance to 0 for hounds only or 1 for Carrion only. Omit alternate and chance for fixed groups. The server locks the strike direction, advances the jump between 310 and 958 ms, checks range and facing at impact, and sends animation timing in snapshots. Players can evade during windup. Leap cooldown is 5.5 seconds. Tests live in tests/combat_test.gd.

## Hooks and helpers added for the statuses part

- `combat_speed_scale(kind) -> float` multiplies a monster's speed (every part).
- `kill_mob(mob, now_ms)` and `kill_player(peer_id, now_ms)` finish a creature whose life ran out, so a
  part that takes life (damage over time) goes through the same death path as a swing.
- `combat_message(peer_id, fighter, message, now_ms)` lets a part handle client messages the parent does not
  know (null if not its message, "" if handled, otherwise the reason it is denied).
- `combat_healing_scale(fighter)` scales life a player is healed (corrupted), and `heal_player` gives it.
- `aim(peer_id, target)` and `strike(peer_id, mob, attacker, now_ms)` are the target checks and the hit
  that `attack` is made of, so a skill can hit with its own damage through the same rules.
- `combat_mob_spawned(mob)`, `combat_mob_absorb(mob, amount)` and `combat_monster_hit(mob, peer_id, outcome, now_ms)`
  let a part change a monster as it spawns, shield it, and react to its hits; `hit_player`, `absorb_mob`
  and `fighters_near` are what a monster's hit and a nova are made of.
- `mob["last_hit_by"]` is the peer id of the last player who hurt a monster by a hit, a status or thorns.
- Every monster now has its own copy of its kind, so a status or shield on one monster is not on its
  siblings. Settings are unchanged.

## What the snapshot carries (`combat_snapshot_me`, `combat_snapshot_mob`)

| Part | Player (`me`) | Monster row |
|---|---|---|
| combat-energy | `en`, `enmax` | |
| combat-shields | `barrier`, `fortify` | |
| combat-statuses | `st` (status -> seconds left) | `st` |
| combat-skills | `passives`, `cd` (skill -> seconds left) | |
| combat-tiers | | `tier`, `shield`, `phase` |

Without a part its fields are absent, so a client treats every one of them as optional.

## Settings of the skills part

`class_passives` maps a class name to the passive that class starts with (`assault_calibration`,
`reactive_armor` or `evasion_matrix`). The default pairing is this port's own; change it in the manifest.

## The character sheet (`{"op":"sheet"}`)

The parent answers a `sheet` request with the class, level, attributes and every numeric stat in the
stat block. Parts can add fields to it with `combat_sheet(fighter)` (combat-rebirth adds `rebirths`,
`points`, `rebirth_level`, `spent`). `read_saved(key)` and `write_saved(key, data)` give parts the
parent's document store as plain data (the real store answers `{"ok","data"}`; a bug read that as
the data itself, so levels and XP did not load in real runs).

## 0.4.0: the walled town

- The safe zone is the whole walled city (`safe_center` [0, 0], `safe_half_extent` 138 m). No
  attack is accepted from inside it or at anything standing in it (reason `"safe"`).
- Monsters live in the fields outside the walls (six groups, 45–60 m beyond them) and are turned
  back if a step would take them into town.
- New hooks: `combat_mob_step` (a part runs a monster itself: town guards), `combat_mob_idle` (a
  monster with nobody to chase: roaming) and `combat_attack_refused` (warnings, outlaws).
- New calls for parts: `add_mob(owner, kind_id, kind, home)` / `remove_mobs(owner)` (monsters a
  part owns), `mob_hits_mob(attacker, target, now_ms)` and `player_position(peer_id)`.
- A spawn group may set `"roam"` (metres) for the roaming part. A monster kind with `"no_reward"`
  gives no XP or loot.
- New parts: `roaming` (idle wandering) and `guards` (City Guards, level 140).
Tests: `tests/town_test.gd`.

## Spells and MP

- `spellbook`: spells are learned (Elder Wenna, or spell books from monsters) and belong to
  classes; see its README.
- `energy` 1.1.0: MP is for spells. Basic attacks are free and MP refills at 15% of the old speed
  (3 a second, plus 0.03 a Willpower point), so a full 100 MP is about eight Thunders in a row.
  Settings `swings_cost_mana` and `regen_scale` bring back the original energy.

## 0.4.4: danger rising with distance, and bandit camps

- 28 monster groups (186 monsters): the twelve 100–120 m out, eight more at 165 m and eight larger
  ones at 225 m, all on the city's map.
- New parts: `danger` (monsters gain a level every 25 m past 60 m from town, with more life,
  damage and defence, so more XP and gold) and `camps` (three bandit camps 240–305 m out that raid
  the town gates every 20–35 minutes). See their READMEs. Tests: `tests/camps_test.gd`.

**Class spells** (combat-skills, setting `class_spells`): Thunder for Sorcerers strikes a monster up
to 14 m away for (20 + 4 a level) x (1 + 1% an Intelligence point), 20 MP, 2.5 s cooldown; Heal for
Clerics restores 22% of max life plus 0.2% a Willpower point, 25 MP, 3 s. Other classes are refused
with "class". New characters also start with a class weapon, chest and boots (items-starter-kit).
