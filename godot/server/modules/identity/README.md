# Player identity (`identity` 0.2.0)

A parent module: what the community's left panel and profile pages show about a player beyond
their account. Built **only from events the game's own modules publish**, never from what players
type:

| Event | From | Gives |
|---|---|---|
| `world.joined` / `world.left` | world-network | the character last played, and "playing now" |
| `combat.progress` {level \| rebirths} | combat-progression, combat-rebirth | level and rebirths |
| `guild.membership` | guild | guild name and rank |
| `items.worn` | items-equipment | equipped items with rarity colours |

Privacy per part (`character`, `guild`, `playing`, `gear`): public, friends or private, set only
by the owner. Blocks and a hidden profile hide the whole identity (answered like an unknown player).

Routes: `GET /v1/identity/view[?user_id=]`, `POST /v1/identity/privacy`. Service `identity.core`
(`add_part`, `remove_part`); parts implement `identity_view` and `identity_route`.
Documents: `i<user id>` per player and `owners` (character key → username).

| Part | What it adds |
|---|---|
| [`identity-achievements`](achievements/) | badges from game milestones and the title a player wears |

Tests: `tests/identity_test.gd` (stand-ins), identity section of `tools/test_p7_modules_http.py` (real server).

0.2.0: `playing_visible(owner, friend)` on `identity.core`, so presence shows what a friend is
playing only when their "Playing now" privacy allows it.

It also keeps each character's look (`appearance.look`: body, hair and gear on show, up to
4,000 characters) and shares it with the gear, so the profile showcase shows the real character.
