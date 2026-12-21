# Items: Equipment (`items-equipment` 0.1.0)

A sub-module of `items` that also plugs into `combat`. Rolled gear from the bag is worn in its slot
(Head, Chest, Shoulders, Arms, Hands, Legs, Boots, Core, Amulet, Weapon), one piece per slot.

- `{"op":"equip","slot":n}` wears bag slot n; what was worn there swaps into that bag slot.
- `{"op":"unequip","worn":"head"}` takes it off into the bag (needs a free slot).
- The server answers `{"op":"worn","slots":{slot: view},"bp":total}` after joining and each change.
- Refusals: `slot`, `not_gear`, `class` (bound to another class), `empty`, `full`.

Worn gear is saved on the bag itself (part record `items-equipment`), so a swap is one save and can
never duplicate or lose an item. Worn gear adds to combat stats through `combat_stats`: weapon base
damage to damage, other base values to armour, each affix to its stat (percent affixes as
fractions; Fire, Lightning and Physical Resistance to resistance ratings). Attack Speed, Cooldown
Reduction and Movement Speed have no combat stat yet, so they show but do nothing for now.

Switched off: nothing can be equipped and worn gear adds nothing; it stays saved and counts again
when the part is back. Works without combat (no stats, everything else the same).
Tests: `tests/items_test.gd`.
