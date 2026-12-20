# Items: Loot (`items-loot` 0.1.0)

A sub-module of `items` that also plugs into `combat`. When a monster dies its gold is shared among
the players who hurt it, by damage dealt, and goes straight into their bags (the player sees the new
gold through the normal bag update).

`gold = (gold_base + gold_per_level * monster level) * tier multiplier * (0.75 to 1.25)`

Defaults: base 3, 2 per level; tiers regular 1, elite 2, enhanced 2.5, boss 8, uber 14, world 25.
These are placeholders chosen here, because the browser game never recorded its drop tables.
Items other than gold do not drop yet. Switched off: monsters drop nothing.
Tests: `tests/items_test.gd`.
