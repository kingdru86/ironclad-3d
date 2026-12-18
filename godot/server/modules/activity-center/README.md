# Activity Center server provider 1.0.0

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

## Family: parent and parts (1.1.0)

The Activity Center is a parent with three parts, each its own module with its own switch.
Every route path, the `feed` and `reports` documents and the migration stay exactly as above;
the parts keep their data in the parent's feed document.

| Module | Folder | Routes | Switched off |
|---|---|---|---|
| `activity-center` (parent) | `./` | `GET /feed`, `POST /preferences`, `POST /report`, `GET /reports`, `POST /reports/resolve`; `record_activity` for trusted milestones | The whole activity center |
| `activity-posts` | `posts/` | `POST /posts`, `POST /edit`, `POST /delete`, `GET /image` | Those routes answer 404; saved posts still show |
| `activity-comments` | `comments/` | `POST /comment`, `POST /comment/delete`, `POST /react` | Those routes answer 404; saved comments and reactions still show |
| `activity-filters` | `filters/` | `?filter=friends`, `games`, `posts` on the feed | Every filter is ignored and the whole feed is returned |

The parent offers the service `activity.feed` (itself). A part finds it when it starts and calls
`register_part(id, self)`; it offers `activity_routes()` and/or `activity_filters()` and uses the
parent's shared rules (`can_view`, `is_blocked_with`, `is_moderator`, `allow`, `text`,
`has_forbidden_chars`, `find`, `find_comment`, `new_id`, `publish`, `result`). Every change still
runs as one step: on a refused request or a failed save the state is put back and no event is
published. Parts never call each other. Per-player limits are unchanged (deleting posts and
comments still shares one limit).

Tests: `tests/activity_module_test.gd` (with all parts attached) and
`tests/activity_family_test.gd` (parent alone, each part alone, a part without its parent, and
the module host's start and stop order).
