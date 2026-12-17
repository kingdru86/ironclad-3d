# Arena protocol v4

Both projects use Godot high-level multiplayer over ENet at /root/Arena. Keep shared/link.gd and the engine version aligned. The server is peer 1. Clients never supply a peer ID. The server keys sessions by RPC sender and removes them on disconnect.

Reliable channel 0 carries request(version int, command String, data String) and server notice(message String). Maximum eight requests per peer per 200 ms tick, 96 characters of data. Unsupported versions receive a notice. Invalid gameplay commands are ignored.

| Command | Data | Server behavior |
|---|---|---|
| login | 64 hex device key, ASCII identifier up to 14 characters, slot 1 or 2, separated by pipes | Verify device hash and exclusive character session |
| leave | empty | Release the current character before closing the connection |
| move | x,y decimal tile | Route around blocked cells, one orthogonal step per tick |
| travel | empty | Switch zones on gate |
| attack | empty | Hit first adjacent living Raider |
| take | empty | Consume one nearby drop for one scrap |

The last action per tick wins. Dead characters cannot act. Distance for melee and pickup is at most 1.5 tiles.

Server snapshot(frame Dictionary) uses unreliable ordered channel 1 every tick. Full frames include me (tag), zone (0 city, 1 Wastelands, 2 gardens, 3 wharf), pilots (zone tags mapped to [Vector2i position, HP]), scrap (private count), bots (pos, spawn, hp, wake tick) and loot (pos, expires tick). Clients replace the entire view on receipt. Never include login proofs in frames.

Snapshots also include minute (integer 0–1439), the shared city clock sampled once per tick. Clients without this field display noon for compatibility.

Version 3 requires matching clients and server. The original zone IDs and character records remain valid. Outside the city, coordinates run from 0 through 511 on each axis. The original city bridge coordinates still extend to -3. The server moves the player to the linked map on reaching the final plank. Clients cannot supply a destination zone. Travel remains exclusive to the city and Wastelands gate.
