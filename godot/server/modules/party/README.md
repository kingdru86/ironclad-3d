# Parties (server) 0.1.0

A few friends playing together. Route module at `/v1/party/` (the server decides everything):

| Route | What it does |
|---|---|
| `GET state` | your party (members with leader, in game, character, class and world), your invites, and `joinable` (friends in an open party with room) |
| `POST invite {username}` | invite a friend (starts a party with you as leader if you have none); they get a notification |
| `POST answer {party, accept}` | accept or decline an invite (accepting leaves any party you were in) |
| `POST join {username}` | JOIN PARTY: join a friend's open party that has room |
| `POST leave` | leave; the next member leads, and a party of one ends |
| `POST kick {username}`, `POST open {open}` | leader only |

Up to `max_members` (4) per party; invites last `invite_seconds` (300). Blocked players can be
neither invited nor joined. Parties live in memory: a restart ends them and nothing is saved, so
removing the module loses nothing else.

For other modules: the `party.core` service (`members_of(user)`) and the `party.changed`
{party, members} event. Shared experience or loot are not part of this version.
Tests: `tests/party_test.gd`.
