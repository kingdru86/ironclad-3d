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
