# Items: Potions (`items-potions` 0.1.0)

A sub-module of `items`. Using an item whose `use` is `heal_potion` or `mana_potion` calls the
combat vitality or energy part: 60 now plus 0.4 a second for 10 seconds. The potion is only used up
when it worked, so a dead player or a missing combat module keeps it. Switched off: potions stay in
the bag. Tests: `tests/items_test.gd`.
