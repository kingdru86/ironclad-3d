# Server status (server) 0.1.0

What the community's SERVER panel shows. Route module at `/v1/status/`:

- `GET summary` → `status` ("online", or "maintenance" once a notice's time has come),
  `uptime_seconds`, `population` {total, worlds: {Eternal, Seasonal, Blitz…}, max} when
  `world-network` (0.5.0+) runs, and `maintenance` {message, starts_at} or null.
- `POST maintenance {message, starts_at}` posts the notice (up to 200 characters, from now to 30
  days ahead); `{clear: true}` removes it. Staff with `server.manage` only.

The notice is the only thing saved (document `maintenance`). Without `world-network` there is
no population. Tests: `tests/hub_status_test.gd`.
