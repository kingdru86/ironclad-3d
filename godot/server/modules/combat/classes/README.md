# Combat: Classes (`combat-classes` 1.0.0)

The stat block for each of the six classes: Warrior, Trojan, Archer, Sorcerer (fire and the
elements), Paladin and Cleric (the water healer). Sorcerer and Cleric are the browser game's
Pyrocore and Aegis; Paladin is this game's own holy fighter. A character saved as a Mage plays as
a Sorcerer, and any other class not listed fights as a Warrior.
Which weapons each class may use is in the items module (`modules/items/gear.gd`, `CLASS_GEAR`).

Switched off: every player fights with the parent's fallback block as a "Fighter".
Tests: `tests/combat_test.gd`.
