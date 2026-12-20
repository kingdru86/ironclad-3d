# Combat: Rebirth (`combat-rebirth` 0.1.0)

A sub-module of `combat`. At `rebirth_level` a player can be reborn: the character returns to
`restart_level` with no XP, counts one rebirth more and gets stat points to spend on Strength,
Dexterity, Intelligence or Willpower.

| Setting | Default | Meaning |
|---|---|---|
| `rebirth_level` | 120 | level needed to be reborn (the level cap is 140) |
| `restart_level` | 15 | level after a rebirth |
| `points_per_rebirth` | 10 | stat points earned by each rebirth |

The defaults are first-pass: the reference game page gives only the level 120 requirement and
the restart at level 15, and says points are placed by hand. The points per rebirth are ours
to tune. Spending is permanent. There is no item cost for a rebirth yet (items arrive with crafting).

## Messages

client `{"op":"allocate","attribute":"strength","amount":1}` and `{"op":"rebirth"}`;
server replies with a fresh `{"op":"sheet", ...}` (the sheet now also carries `rebirths`, `points`,
`rebirth_level` and `spent`) or `denied` with `attribute`, `points` or `rebirth`.

## Saving

`rebirths`, unspent `points` and `spent` per attribute are saved per character in the parent's
documents under `rebirth_<character key>`. Bonus points reach the stats through
`fighter["bonus_attributes"]`, which `combat-attributes` already adds. Without `combat-attributes`
points can be spent but change nothing.

## Switched off

Nothing can be spent or reborn; saved points wait. Tests: `tests/combat_test.gd` (`test_rebirth`).
