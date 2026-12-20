# Items (`items` 0.1.0)

The bag every character carries: gold and up to `capacity` (30) item slots. The server owns it,
so a client can only look, use and discard. Saved per character in this module's own documents as
`bag_<character key>`; if the store cannot be read the join is refused, so an empty bag never
overwrites the real one.

| Client sends | Server replies |
|---|---|
| `{"op":"join"}` / `{"op":"bag"}` | `{"op":"bag","gold","capacity","slots":[{slot,uid,id,name,type,qty,...}]}` |
| `{"op":"use","slot":0}` | `{"op":"used","id"}` or `{"op":"denied","reason"}` |
| `{"op":"discard","slot":0,"qty":1}` | the new bag |

Denied reasons: `slot`, `use` (nothing to do with it), `unavailable`, `busy` (ops closer than 40 ms).

## Service `items.core` (for other modules)

`add_item(peer, id, qty) -> int added`, `count_of(peer, id)`, `add_gold(peer, n) -> int added`,
`take_gold(peer, n) -> bool`, `gold_of(peer)`. Death bags, the trader, loot and the market will use these.

## Parts

| Part | Folder | What it adds | Switched off |
|---|---|---|---|
| `items-rarity` | `rarity/` | rarity (white, light green, blue, red, purple) and Battle Power: rarity 1-5 + enhancement (max 12) + 3 per socket (max 2) + 2 per greater affix | no colour or BP in the view |
| `items-potions` | `potions/` | Heal and Mana Potions work through combat (60 at once + 0.4 a second for 10 seconds) | potions stay in the bag |
| `items-loot` | `loot/` | monsters drop gold, shared by damage dealt (placeholder numbers, see its README) | monsters drop nothing |

Hooks a part may implement: `items_use(peer, item, def)` and `items_describe(item, def)`.

## Settings

`capacity` and `items` (id -> `{name, type, stack, rarity, sell, use}`) in the manifest defaults.
The five starter items are placeholders; the real catalogue arrives with loot and crafting.

## Not yet (waiting for the original rules or later modules)

Equipment slots feeding combat stats, sockets and gems, affix rolls, enhancement actions, the trader
and market, death bags. Rules the browser game never recorded stay out rather than invented.
Tests: `tests/items_test.gd`.
