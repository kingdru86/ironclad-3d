# Items: Death Bag (`items-deathbag` 0.1.0)

A sub-module of `items` that also plugs into `combat` (through `combat_player_killed`). Albion-style
full loot: when a player dies, everything in their bag and everything they wear (`drop_worn`)
drops into their remains where they fell. Gold is kept.

- Anyone, the owner included, may open the remains within `reach` (4 m) and take items, one at a
  time or everything that fits: `{"op":"open_remains","remains":id}`,
  `{"op":"take_remains","remains":id,"index":n}` (n = -1 for all).
- Players within `view_range` (60 m) are sent the remains near them about once a second.
- After `expire_minutes` (45) the remains and what is left in them are gone. (Sending leftovers to
  the recovery shelf and market comes with the treasury.)
- Remains are saved in this part's own documents, keyed by real time, so a restart does not wipe
  anyone's kit; remains whose time ran out while the server was down are dropped on load.

Switched off: dying drops nothing. Tests: `tests/items_test.gd`.
