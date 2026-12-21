# world-network (client)

Puts players who enter the game into one shared world, so they see each other's
characters move in real time. Server side: `godot/server/modules/world-network/`.

## Module boundary
- **Needs:** `core-auth` (session token, `remote_auth`), `core-world` (the player
  controller, `world_root`) and the server module `world-network ^0.1.0`.
- **Core contracts used:** the generic `app_tick(delta, app)` hook in `bootstrap.gd`,
  `PlayerController.fell_out` and `PlayerController.build_placeholder_model()`.
- **Removable:** without this module, without the server module, or when the server cannot
  be reached, the game stays single-player exactly as before. Nothing in core names it.

## Files
- `provider.gd` – the flow: endpoint, character, connect, join, send position, draw others.
- `world_link.gd` – UDP (ENet) connection, DTLS-encrypted when the server says so; signs in
  with the session token. Knows nothing about the world.
- `remote_avatar.gd` – another player: placeholder figure plus name, smoothed movement.

## Protocol
See the header of `godot/server/modules/world-network/server.gd` and of
`godot/server/core/realtime_service.gd`.

## Tests
- `godot/server/tests/world_network_test.gd` – server and protocol, over real UDP.
- `godot/next/tests/world_link_probe.gd` – this module's link against a running server
  (`WORLD_PROBE_URL=https://localhost:8443 WORLD_PROBE_CA=ca.pem`).

## Character
The world joins as the character picked on character select (`app.selected_character`). When
nothing was picked (older flows), it falls back to the newest character of the chosen class,
creating one from the profile's display name.

## Known limits (v0.1.2)
- The server checks speed and world bounds, not walls or terrain.
- All players share one world instance; sector streaming comes with `world-streaming`.

Version 0.1.1 adds remote actor keys for optional motion providers. Protocol, server authority and interpolation are unchanged.
