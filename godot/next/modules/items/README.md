# Items client (`items` 0.1.0)

Keeps the newest copy of the player's bag the server sent (gold, capacity, slots) and publishes it
as the event `items.bag`. Other screens (the BAG panel) draw from it; they send `items.request`,
`items.use {slot}` or `items.discard {slot, qty}`. The server decides everything; refusals come back
as `items.notice {text}`.

Loot on the ground: the drops near you show as beams of light in their rarity colour with their
name; within reach a PICK UP button (or E) asks for the nearest one you may take. Tapping gear in
the BAG shows its rolled stats. Needs `world-network`; switched off or offline, the bag reads empty.
Server side: `godot/server/modules/items`. Tests: `tests/items_client_test.gd`.

What is worn is published as `items.worn`; the worn weapon's model is sent to the character's hand
as `actor.hold {key: "local", model}` (melee weapons use `models/sword.glb`; bows and staves have no
model yet, so the rig's own blade stays). Other players do not see your weapon yet.

UI slots: `items.held_model` (the model a character holds) and, from 0.3.0, `items.icon`
({slot, kind} → the item's icon texture), used by feed cards for rare finds.
