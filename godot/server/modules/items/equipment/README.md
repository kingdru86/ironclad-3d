# Items: Equipment (`items-equipment` 0.1.0)

A sub-module of `items` that also plugs into `combat`. Rolled gear from the bag is worn in its slot
(Head, Chest, Shoulders, Arms, Hands, Legs, Boots, Off-hand, Amulet, Weapon, Cape), one piece per slot.

Hands: any class may wield any kind except the class-only ones (gear.gd `CLASS_ONLY`: bows,
crossbows and quivers are the Archer's, refused with `class`). A
two-handed weapon empties the off-hand into the bag (refused with `full` if there is no room),
except that a bow or crossbow keeps a quiver; an off-hand item is refused (`hands`) while a
two-handed weapon is held. Classes that dual wield put a second one-handed weapon in the off-hand
with `{"op":"equip","slot":n,"hand":"off"}`; it adds half its base damage. Bows, crossbows and
crossbows set the attack range.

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

Bare hands (0.2.1): with no weapon worn, a fighter punches: reach 1.2 m (`UNARMED_RANGE`) and 40% of
the class's damage (`UNARMED_POWER`), whatever the class. Wearing any weapon gives back the class's
reach (ranged weapons set their own). The combat server's range slack is at most half the reach,
so fists must be within about 1.8 m.
