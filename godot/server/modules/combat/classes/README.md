# Combat: Classes (`combat-classes` 1.0.0)

The stat block for each of the twelve classes: Warrior, Trojan, Archer, Mage (fire), Paladin,
Assassin, Cleric (water healer), Monk, Duelist, Dragon Warrior, Windwalker and Thunderstriker.
Most come from the browser game (Cleric = Aegis, Monk = Lifeforge, Duelist = Bombardier, Dragon
Warrior = Drakon, Windwalker = Zephyr, Thunderstriker = Voltstriker); Paladin is this game's own
holy sword-and-shield fighter. A character whose class is not listed fights as a Warrior.
Which weapons each class may use is in the items module (`modules/items/gear.gd`, `CLASS_GEAR`).

Switched off: every player fights with the parent's fallback block as a "Fighter".
Tests: `tests/combat_test.gd`.
