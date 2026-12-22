# world-network (server)

Authoritative shared world for the 3D client. Uses the core realtime channel
(`core.realtime`, channel `world`) and module documents for saved positions.
Client side and module boundary: `godot/next/modules/world-network/README.md`.

- Enable the transport with `REALTIME_PORT` (see `godot/server/AUTH_STATUS.md`); with the
  port off the module still runs and `GET /v1/world/endpoint` reports `available: false`.
- Settings (manifest defaults, override with `MODULE_CONFIG`): `spawn`, `half_extent`,
  `max_speed`, `speed_tolerance`, `slack_m`, `max_rise_speed`, `max_fall_speed`,
  `interest_radius`, `snapshot_hz`, `save_seconds`, `max_players`.
- Data: one document per character (`p_<hash>`) holding its last position. Disabling the
  module keeps them; nothing else reads them.
- Test: `godot/server/tests/world_network_test.gd`.

0.5.0: `world.players` also has `population()` → {total, worlds: {version: count}, max}, used by
the `server-status` module.
