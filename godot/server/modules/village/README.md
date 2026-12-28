# Village (server)

The townsfolk of the village: who they are, where they stand, what they say, sell and do. All
of it is data in `npcs.json` (setting `npc_file`), so people, lines and stock change without code. Each
person has `at` ([x, z] metres from the plaza), `facing` (degrees; 0 faces north, 90 west,
180 south) and a `look` in the appearance module's format.

| Person | Where | Does |
| --- | --- | --- |
| Marta the Innkeeper | inn porch | rest (full life and MP), storage (vault) |
| Garrick the Smith | forge | sells weapons, shields and armour (levels 1 and 10), buys anything |
| Pell the Merchant | market stall | sells heal and mana potions, buys anything |
| Elder Wenna | Shrine of Dawn | cleanses harmful statuses; teaches your class's spells for gold (op `learn`, with combat-spellbook) |
| Bram, Lysa, Tobin, Old Tomas | inn porch, plaza, windmill | lore and hints |

**Server-checked:** the player must be within 6 m of the person, have the gold and the bag room.
Gear bought is rolled common at the row's level; selling pays 5 + 2 a level + 12 a rarity step for
gear and the item's `sell` value otherwise (one of a stack at a time).

**Dialogue states:** a line may carry `when` with `period` (dawn, day, dusk, night from the world
clock), `min_level` and `visits_below` (how often this character has talked to that person).
The matching line with the most conditions is said. Visits are kept on the character's bag
(part `village`).

**Vault:** 30 items per account and game version (Eternal, Seasonal and Blitz each have their own),
saved in this module's documents. A vault that cannot be read is never overwritten.

Channel `village`: see the header of `server.gd` for the messages. Uses `items.core` and
`world.players`; `combat.core` (rest, cleanse) and `realism.clock` (time-of-day lines) are optional.
Switched off, the villagers are gone; vaults and visit counts stay saved for when it returns.
