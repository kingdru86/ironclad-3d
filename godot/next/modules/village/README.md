# Village (client) — 0.1.0

The townsfolk of Foundry City and talking to them. Pairs with the server module `village`
(`godot/server/modules/village`), which owns every rule: who stands where, what they say, prices,
range, gold and bag room.

## What it does
- Joins the server's `village` channel once per connection and stands each person where the
  server says, as a figure in the shared `actor_visuals` group, dressed by the appearance module
  (`appearance.dress` with key `npc_<id>` and the server's look). Name and trade float above.
- Walk within 5 m: a **TALK** button (or **E**). Tap or click someone in reach to talk too.
- The panel shows their line and what they offer: REST, CLEANSE, FOR SALE (BUY), THEY WILL BUY
  (SELL), and at the inn YOUR VAULT (TAKE) and STORE FROM YOUR BAG (STORE). Buttons only ask;
  refusals show on the status line. Walking away closes it.

## Contracts
- Server channel `village` (see the server README for every op).
- Events: listens to `items.bag` (gold); publishes `appearance.dress` and `village.message`.
- Dependencies: `core-world`, `world-network`. Appearance is optional: without it people stay
  plain stand-ins.

## Switching off
Removes the people, the button and the panel. No data lives on the client; the vault and visit
counts stay on the server.

## Tests
`tests/village_client_test.gd` (client) and `godot/server/tests/village_test.gd` (server).
