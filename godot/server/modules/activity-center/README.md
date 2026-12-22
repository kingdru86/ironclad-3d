# Activity Center server provider 1.3.0

Install through `modules/catalog.json`; core authenticates before invoking the
versioned `handle(method, route, body, context)` contract. The initialization
contract receives a core-owned namespaced document store. Client code cannot
provide viewer identity or trusted friend membership.

Routes: GET `/v1/activity/feed?filter=all|friends|games|posts`, POST
`/v1/activity/posts`, POST `/v1/activity/comment`, POST `/v1/activity/react`, GET
`/v1/activity/image?id=...`, and POST `/v1/activity/preferences`.

Owned logical schema v1: `posts[]` and per-account `preferences{}`. Posts contain
server ID, authenticated author, kind, text, visibility, time, comments, reactions
and optional validated PNG bytes. Provider-only `record_activity` supports trusted
announcements and opt-in achievement/PvP/item/pet/guild/progression events.

MySQL uses core migration 002 and namespace `activity-center` / key `feed`; JSON
development storage preserves the same owned document under the server data
directory. No tables from other modules are accessed. Disable/re-enable preserves
data. Optimistic database revisions reject stale writes; storage failures restore
the in-memory state and return 503. This synchronous snapshot implementation needs
incremental/asynchronous storage and rate limits for production load.

Automated tests: `tests/activity_module_test.gd`, `tools/test_community_http.py`
and the real MySQL integration runner. See the client module README for limitations.

## P6 additions

POST `/v1/activity/edit` (author only), `/v1/activity/delete` (author or moderator),
`/v1/activity/comment` with optional `parent` (replies, one level deep),
`/v1/activity/comment/delete` (comment author, post author or moderator),
`/v1/activity/report`, GET `/v1/activity/reports` and POST `/v1/activity/reports/resolve`
(moderators, `content.moderate`). Per-player limits: 10 posts, 30 edits, 30 comments,
120 reactions, 10 reports and 60 deletions per hour. Blocked players neither see nor reply
to each other. Comments saved before replies existed receive ids when the feed loads.
Tests: `tools/test_posts_http.py`.

## 1.1.0

Starts through `module_start` (the core's document store) and listens for
`activity.milestone` {user, kind, title, text}, which game modules publish: every 10th
level and the cap (`combat-progression`), rebirths (`combat-rebirth`), founding and joining a
guild (`guild`). Each is recorded with `record_activity`, so only players who turned on
automatic sharing get one, at their chosen visibility. Posts, announcements, text with
control characters and payloads without a user are ignored.

## 1.2.0

- New kinds: `share`, `boss`, `territory`, `event`; a third visibility, `private` (Only me).
- POST `/v1/activity/share` {id, body, visibility}: shares a post the player can see to their
  own feed (not a share of a share, not an Only me post); the card carries the original.
  Publishes `activity.shared`.
- POST `/v1/activity/announce` {title, body, pinned} and `/v1/activity/pin` {id, pinned}: staff
  (`content.moderate`) only. Pinned announcements (at most 3) come first in every feed.
- `/v1/activity/preferences` also takes `kinds` {kind: bool}: each milestone kind can be shared
  or kept back on its own.
- Milestones keep their details: `item` {name, rarity, color, kind, slot}, `guild`, `opponent`,
  `result`. Loot publishes a rare find for Legendary and better drops.
- Filters: Games leaves out posts, shares and announcements; Posts covers posts and shares.
  Limits: 20 shares and 10 announcements an hour.

## 1.3.0

GET `/v1/activity/highlights`: the week's most-liked posts the viewer may see (at least one
reaction, shares left out), most liked first, at most 3, each with a 140-character preview.
