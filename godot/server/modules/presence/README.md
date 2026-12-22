# Friend presence (server) 1.1.0

Who among your friends is online, away or busy, and who is in the game world. Route module at
`/v1/presence/`:

- `POST heartbeat {state}`: `online`, `away`, `busy` or `invisible` (12 a minute).
- `GET friends`: your friends seen in the last `ttl_seconds` (120), not invisible and not
  blocked either way: `{username, state}`, plus `in_game: true` while one of their characters is
  in the world (from `world.joined` / `world.left`) and `playing: {character, world}` unless their
  identity privacy for "Playing now" hides it (asks `identity.core` `playing_visible` when
  identity runs).

Everything lives in memory: nothing is saved, so removing the module loses only the dots.
Tests: `tests/presence_test.gd`, `tools/test_friends_http.py`.
