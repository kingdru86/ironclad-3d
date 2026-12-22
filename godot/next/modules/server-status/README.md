# Server status (client) 0.1.0

The **SERVER** panel on the community Home (UI slot `hub.rail.status`): ● Online or ● Maintenance,
how many are playing in each game version, and any maintenance notice with its local start time.
Reads `GET /v1/status/summary` from `godot/server/modules/server-status`; staff post notices with
`POST /v1/status/maintenance` (`server.manage`). Switched off, the panel is simply not there.
Tests: `tests/hub_rail_test.gd`.
