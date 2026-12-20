# Items client (`items` 0.1.0)

Keeps the newest copy of the player's bag the server sent (gold, capacity, slots) and publishes it
as the event `items.bag`. Other screens (the BAG panel) draw from it; they send `items.request`,
`items.use {slot}` or `items.discard {slot, qty}`. The server decides everything; refusals come back
as `items.notice {text}`. Needs `world-network`; switched off or offline, the bag reads empty.
Server side: `godot/server/modules/items`. Tests: `tests/items_client_test.gd`.
