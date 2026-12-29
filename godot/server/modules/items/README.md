# Items (`items` 0.4.0)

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

`add_item(peer, id, qty) -> int added`, `add_gear(peer, gear) -> bool`, `count_of(peer, id)`,
`free_slots(peer)`, `add_gold(peer, n) -> int added`, `take_gold(peer, n) -> bool`, `gold_of(peer)`,
`send_to(peer, message)`, `deny(peer, reason)`, `peers()`, `bag_of(peer)`, `part_data(peer, part)`,
`key_of(peer)`, `commit(peer)`, `describe_item(item)`, `part(id)`. Parts may keep their own record on the saved bag (`part_data`). Death bags, the trader, loot and the market will use these.

## Parts

| Part | Folder | What it adds | Switched off |
|---|---|---|---|
| `items-rarity` | `rarity/` | rarity (white, light green, blue, red, purple) and Battle Power: rarity 1-5 + enhancement (max 12) + 3 per socket (max 2) + 2 per greater affix | no colour or BP in the view |
| `items-potions` | `potions/` | Heal and Mana Potions work through combat (60 at once + 0.4 a second for 10 seconds) | potions stay in the bag |
| `items-equipment` | `equipment/` | wear rolled gear in its 10 slots; worn gear adds to combat stats | nothing can be worn; worn gear stays saved |
| `items-deathbag` | `deathbag/` | dying drops your bag and worn gear as remains anyone can loot for 45 min; gold is kept. What is left then is announced as `items.remains_expired` (the economy's recovery shelf takes it) | dying drops nothing |
| `items-loot` | `loot/` | monsters drop gold (shared by damage) and sometimes rolled gear that lies on the ground: the top damage dealer gets 60 s first pick, then anyone, gone after 5 min | monsters drop nothing |

Hooks a part may implement: `items_use(peer, item, def)`, `items_describe(item, def)`,
`items_op(peer, message) -> bool` (ops the parent does not know, such as `pickup`), `items_tick(delta)`,
`items_joined(peer)` and `items_leaving(peer)`.

## Rolled gear (`gear.gd`)

Ported from the browser game's items engine: 10 slots (Head, Chest, Shoulders, Arms, Hands, Legs,
Boots, Off-hand, Amulet, Weapon, Cape), rarity weights per monster tier (regular 45/30/20/4.9/0.1 up to world
bosses 0/0/27/70/3), 0/1/2/3/5 affixes by rarity drawn from the 23 the slot allows, base damage or
armour, item level = killer level +-7, 2% class-bound, 0.1% hidden weapon traits. The item-level curve
runs to 140 (the original capped at 70). Stored in a bag slot as `{"id":"gear","gear":{...}}`; it
never stacks. It is worn through the `items-equipment` part.

Armour (head, chest, shoulders, arms, hands, legs, boots) also has a `style`, rolled 0-7 on every
drop: 0 is the family's first look, 1-7 the named sets (plate: Wyrmguard, Dawnwing, Glacier,
Dreadhorn, Praetorian, Jadeguard, Star Regent; leather: Wayfinder, Red Fox, Night Raven, Snow Lynx,
Dune Runner, Corsair, Wild Hunt; cloth: Ember Sage, Lotus Keeper, Frost Oracle, High Scholar,
Stormcaller, Moon Seer, Solar Hierophant). It changes only the look and the name ("Azure Night Raven
Breastplate"); stats come from the family (`model`). Saved gear without a style is style 0, and
appearance-gear sends a style in the look only when it is above 0, so older clients still draw
everything else.

Weapons are 14 medieval kinds. One-handed (1x damage, the off-hand stays free): sword, axe, mace,
dagger, rapier, claws, wand. Two-handed (2x damage, both hands): greatsword, greataxe, warhammer,
glaive, longbow, crossbow, staff. The off-hand holds a shield, orb, tome or quiver. Any class may use
any of them except the class-only kinds (`CLASS_ONLY` in gear.gd: bows, crossbows and quivers are
the Archer's), and 60% of weapon and off-hand drops are rolled from the killer's own kit (`CLASS_GEAR`).
Gear saved under the original's robot names and its Core slot is read as its medieval match.

## Settings

`capacity` and `items` (id -> `{name, type, stack, rarity, sell, use}`) in the manifest defaults.
The five starter items are placeholders; the real catalogue arrives with loot and crafting.

## Not yet (waiting for the original rules or later modules)

Equipment slots feeding combat stats, sockets and gems, affix rolls, enhancement actions, the trader
and market, death bags. Rules the browser game never recorded stay out rather than invented.
Tests: `tests/items_test.gd`.

## Staff gifts

`staff_give(user, kind, level, rarity)` rolls one weapon or off-hand for a player: straight into
their bag when they are in the world with room, otherwise kept in a waiting-gifts document (up to
20) and delivered as they next enter the world. Only the core's `POST /v1/admin/items/give` calls it, after checking the
`items.manage` permission (Administrator) and writing an `items.give` audit entry. The Staff
Console's Items tab is the button for it.

