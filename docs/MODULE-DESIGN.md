# Module design standard: parent modules with plug-in sub-modules

Decided by the owner on 18 Dec 2026 and binding for every new system.

## The rule

Every system is a **parent module** that owns the basics and a small, stable surface for others to plug into.
Everything beyond the basics is a **sub-module**: its own folder, manifest, tests and on/off switch, listing the
parent under `requires`. Changing, replacing or adding a feature means touching one sub-module, never the whole system.

- **Parent:** small. Holds shared settings, the shared data shape and the extension points. It works alone.
- **Sub-module:** one job. `requires` its parent (and nothing else it can avoid). Registers with the parent when
  enabled and unregisters when disabled. Removing it loses no data that other modules need.
- **Between sub-modules:** no direct calls. They talk through the parent's extension points, or through a named
  service (`provides` / `uses`) that may be missing. A missing service means "do nothing", never an error.
- **Switching off:** a parent cannot be switched off while a sub-module runs (the host refuses). Removing a parent
  leaves its sub-modules off and the rest of the game running.
- **Core files:** adding a sub-module never edits a core file or its parent.
- **Tests:** each sub-module is tested on its own, with the parent alone, and with a sibling missing.
- **Both sides:** a server module and its client module share an id, so a missing server module turns the client off.

## Ask the owner before splitting or merging

When reading code and a module looks like it should be broken into sub-modules, or several small ones should be
bundled, **stop and ask the owner first**, naming the module, the proposed parts and what stays the same. The owner
approves or denies. Do not split or merge on your own judgement. This applies to every assistant and to new and
existing code.

Already approved by the owner (18 Dec 2026): combat, profile, messenger and the rest of social, performance-guard,
the profile and community bundles, and the realism family.

## Combat: parent, classes, and the pieces that change a hit

`combat` is the parent: a hit, damage, health, death, respawn, the safe zone, the target and the shared messages.
It works alone with plain hits. Approved by the owner on 18 Dec 2026:

- `classes` is a module (the class family) and **each class is its own sub-module** under it: warrior, trojan, archer,
  mage, paladin, assassin. A class supplies its stats, growth per level and attack style. Adding a class means adding
  one folder; removing one leaves the others. A character whose class is missing fights as the default class.
- New classes are added from a text template: fill in `docs/classes/CLASS-TEMPLATE.txt` (fifteen questions), run
  `python tools/class_template.py add FILE`, and the class file lands in `godot/server/classes/`. See that folder's README.
- Pieces that change how a hit works are sub-modules of the combat parent, each asking the parent to adjust a hit:
  `critical`, `attack-speed`, `stats`, `elements` (later one per realm), `mana-magic`, `progression` (experience, levels).
- Sub-modules never call each other. Order and stacking are settled by the parent's hit pipeline.
- The existing combat code (branch `feature/combat-pve`, written earlier by Claude) is split into these pieces without
  changing its behaviour, tests, routes or stored data. The first step is a full read, then a split proposal for the
  owner to approve.

## Naming

Parent `combat`, children `combat-critical`, `combat-attack-speed`, `combat-elements`. Realism follows the same
pattern: `realism` with `realistic-time`, `realistic-spawns` (later weather, water, plants).

## Worked example

`realism` (parent) → `realistic-time` (provides the `realism.clock` service) → `realistic-spawns` (uses it).
Remove the clock and spawns hide nothing; remove the parent and both stay off.

## Plan to bring existing modules to the standard

Done so far, each on its own branch with a README in its module folder: combat (`feature/combat-family`),
performance-guard (`feature/performance-guard-family`), messenger (`feature/messenger-family`), the client side of
notifications (`feature/notifications-family`), the activity center (`feature/activity-family`), chat rooms
(`feature/chatrooms-family`) and the staff console (`feature/staff-console-family`).

One module per commit, behaviour unchanged, its tests kept green, most valuable first.

| Order | Module | Parent keeps | Sub-modules to split out |
|---|---|---|---|
| 1 | combat (branch `feature/combat-pve`, not yet merged) | hit, damage, health, death, respawn | classes (one sub-module per class), critical, attack-speed, stats, elements, mana-magic, progression |
| 2 | performance-guard (client) | profile detection, settings storage | fps-guard, graphics-presets, lod-tools, battle-test |
| 3 | messenger (client 1,224 lines) | the window, buddy-list frame, shared message rules | im, rooms, friends, reports |
| 4 | notifications | store and read state | bell UI, per-type rules, delivery |
| 5 | activity-center | activity feed | posts, comments and reactions, feed filters |
| 6 | chatrooms | rooms and members | moderation, history |
| 7 | staff-console | permission gate | accounts, reports, modules, audit |
| 8 | groups, events, library, showcase | core records | visibility rules, display modes |
| 9 | profile-media, profile-avatars, presence | core records | uploads, portraits, status |

Combat is first because the owner will add stats, elements, critical strikes, attack speed and mana next, but its code
lives on another branch, so the new parent and children are built fresh here as `combat` modules and joined later by a
small hookup, not a rewrite.

## Family folders

Modules that belong together live in one folder named for the family, with the parent's own files at its top and
each part in its own sub-folder: `godot/server/modules/realism/` holds `manifest.json` and `server.gd` for the parent,
then `time/` and `spawns/`. The catalog lists each manifest by its path (`res://modules/realism/time/manifest.json`),
so a part keeps its own id, switch, routes and stored data wherever its folder is. `tools/modules.py remove` finds a
module by id, not by folder. Ten small font modules would sit as `modules/fonts/<name>/` under one `fonts` parent.

## Profile: a parent that other modules add sections to

`profile` is a parent module whose extension point is the **profile section**. A sub-module adds one section to
every profile: a crown for a PvP champion, a mount, a 3D rendering of a crown, a seasonal badge, a holiday frame.
Parts that ship with the family: avatars, media (uploads), presence.

How a section works (design, not yet built):
- The parent keeps the profile and its layout. A section sub-module registers `{id, label, slot, order}` with it and
  supplies the data for a given account and the widget that draws it. The profile shows the sections that are on.
- The server side of a section owns its own stored data (for example the crowns an account has won) and answers a
  "what does this account show" question. The parent never reads a section's data directly.
- Each section has its own switch, and an optional **schedule** in its config: `active_from` and `active_until`
  dates, with `yearly: true` for holidays and seasons. Outside the schedule the section is hidden from every profile and
  its data is kept, so it comes back next season with nothing lost.
- Remove a section and profiles simply lose that box. The profile itself and every other section keep working.

## Messenger: a parent with its own sub-modules

`messenger` is the parent for everything that runs in the pop-out messenger window, which plugs into the game core.
Its parts, each its own sub-module in `modules/messenger/<part>/`:
- `im`: one-to-one messages, the conversation list, unread counts, blocking (today's messenger module).
- `rooms`: chat rooms (today's chatrooms module).
- `friends`: the buddy list and add-friend screens. The friend records and their routes stay in core
  (`/v1/friends` is reserved), so this part is the window's view of them and stays removable.
- `reports`: report a message and the staff review queue.
The parent owns the window, the buddy-list frame, the shared message rules (size, rate limits, blocks) and the
registration point where a part adds a tab or a list. The window keeps working with any part missing.

Order: after combat, and as part of the Social family. Routes, data keys and the window's look stay exactly as they are.

## Bundling tiny modules (owner decision, 18 Dec 2026)

A module too small to stand on its own is folded into a family parent instead of staying a lone file. A family parent
is one module with one manifest and one switch; its parts live in one folder. A part is split into its own sub-module
only when it can change, switch off or be replaced independently.

| Family parent | Folds in (lines, server / client) | Notes |
|---|---|---|
| `profile` | profile-avatars (37 / 83), profile-media (246 / 265), presence (85 / 52) | one profile family; uploads stay a sub-module because of size and limits |
| `community` | groups (356 / 134), events (257 / 117), library (233 / 127), showcase (193 / 132) | four near-identical shapes (owner, visibility, caps) share one base |
| `realism` | realistic-time, realistic-spawns, later weather, water, plants | already a parent; these stay sub-modules because each has its own clock-reading job |

Rules for a merge: keep every route path, stored document namespace and migration id exactly as today, so no data
moves; keep each part's tests passing unchanged; one family per commit; remove nothing from the game. A merge that
would change a route or a data key is not done without the owner's say.

## What not to do

Do not split for its own sake: a 40-line module stays one module. A split is justified when a part can change,
be switched off, or be replaced on its own.
