# Items: Rarity (`items-rarity` 0.1.0)

A sub-module of `items`. Adds `rarity`, `color` and `bp` to every item in the client's bag view.
Battle Power follows the browser game's confirmed rules: Common 1, Uncommon 2, Rare 3, Legendary 4,
Mythic 5, plus 1 per enhancement level (to +12), 3 per socket (max 2) and 2 per greater affix.
Set bonuses, gem ranks and level BP are left out until they are confirmed.
Switched off: items show no colour or BP. Tests: `tests/items_test.gd`.
