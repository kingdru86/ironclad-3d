# Items: Loot (`items-loot` 0.2.0)

A sub-module of `items` that also plugs into `combat` and reads positions from `world.players`.

**Gold:** when a monster dies its gold is shared among the players who hurt it, by damage dealt:
`(gold_base + gold_per_level * level) * tier multiplier * (0.75 to 1.25)` (placeholder numbers).

**Gear:** with a chance per tier (`drop_chance`: regular 8%, elite 25%, enhanced 40%, bosses always)
a piece of gear is rolled on the spot with the browser game's rules (`../gear.gd`) for the top damage
dealer's level and laid on the ground where the monster died. For `owner_seconds` (60) only that
player may take it, then anyone may; after `expire_seconds` (300) it is gone. Players within
`view_range` (60 m) are sent the drops near them about once a second; `{"op":"pickup","drop":id}`
within `pickup_range` (4 m) puts it in the bag. Refusals: `gone`, `far`, `not_yours`, `full`.

When a `game.rates` service (game versions) is running, the gear-drop chance is multiplied by
the top damage dealer's `drop_rate` (Blitz: 2x). Switched off: monsters drop nothing. Tests: `tests/items_test.gd`.

Rare finds (0.4.0): a Legendary or Mythic drop picked up publishes an `activity.milestone`
(`milestone: rare_item`, `value`: rarity rank, `item` {name, rarity, color, kind, slot}), so it
can reach the finder's feed and earn identity badges.
