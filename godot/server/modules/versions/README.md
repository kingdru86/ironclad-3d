# Game versions (`versions` 0.1.0)

A parent module: what makes **Seasonal** and **Blitz** characters play differently from
**Eternal** ones. Each version other than Eternal is a part that hands its rules to the parent:

| Part | Default rules (manifest config) |
|---|---|
| [`versions-seasonal`](seasonal/) | 90-day seasons, normal XP and drops; a season's end gives the island new map layouts |
| [`versions-blitz`](blitz/) | 45-day rounds (half a season), 4x XP and 4x gear-drop chance (4x Seasonal's rates) |

- Round 1 starts when a part first plugs in; each round lasts `days`. A round keeps the length it
  started with; a new `days` applies from the next round.
- When a round ends, every character of that version moves to **Eternal** with its level, gear
  and gold (core API `move_characters`), each account is notified once, online players of that
  version are signed out of the world (they come back as Eternal), the event
  `versions.round_ended` {version, number, moved} goes out, and the next round starts. Guilds of
  that version become Eternal guilds; a Seasonal end also starts a new map season (`world-map`).
- If the accounts cannot be saved, nothing moves and the round goes on; the next check retries.

Services: `game.rates` (`xp_rate(peer)`, `drop_rate(peer)`, used by combat progression and
items loot when present) and `game.versions` (`add_version`, `remove_version`, `round_of`,
`end_round`). Channel `versions` tells a player their round. Rounds are one document (`rounds`).
With a part switched off, its characters keep their version but play by Eternal's rules.
Tests: `tests/versions_test.gd`.
