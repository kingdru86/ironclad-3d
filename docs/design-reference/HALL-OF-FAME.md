# Hall of Fame

Status: **PARTIAL — functional beta implementation and production migration deployed; initial authenticated backfill pending**

## Public surface

- `GET /hall-of-fame` is a guest-accessible responsive leaderboard. Its header reads session state for navigation, while rankings use only public projection data.
- The homepage, login, signup, recovery, Hall, Actives, and robot profiles share one session-aware public header. Guests see registration; signed-in pilots see Enter Arena and account actions without another sign-in.
- `GET /api/hall-of-fame` is a public read-only JSON API. Supported parameters are `world`, `category=battle_power`, `page` (1–20), `pageSize` (25 or 50), and an optional `search` of at most 18 characters.
- Results are capped at the Top 500 for the selected active world and ordered by Battle Power descending, level descending, rebirth descending, then opaque public character ID ascending.
- Responses contain only the public robot identity, name, archetype, frame, level, rebirth, Battle Power, rank, and public world metadata. They are CDN-cacheable for a short period and never vary on authentication.
- Ranked robot names open `/robots/[publicCharacterId]`. The guest profile displays the pilot's seven digit public cell number and an allowlist of equipped components, item affixes/gems/upgrades, canonical derived combat statistics, allocated attributes and selected active/passive combat abilities. Internal authentication IDs, unequipped inventory, banks, currency balances, saved alternate loadouts, and raw save payloads are never returned to the page.
- Public equipment cards derive base armor/damage and effective affix values through the canonical item engine, expose player-facing affix/gem names instead of internal keys, and retain Greater Affix, Tempered, rarity, durability, and upgrade context.

## Projection architecture

`server_robot_saves` remains authoritative. The `hall_of_fame_entries` table is a read-optimized projection keyed internally by world, account, and character slot. Internal account IDs are never returned publicly.

`player_accounts.cell_number` is the stable, unique, seven digit public pilot ID shared by every character on the account. Migration `0028_windy_the_watchers.sql` numbers existing accounts in creation order; both registration paths allocate the next number. The existing `user_id` remains the internal authentication and relationship key, so saved characters and sessions retain their owners. Admin account search accepts cell numbers.

Every character has a persisted `publicCharacterId` UUID. New characters receive it at creation. Legacy saves receive it during load or backfill. Deleting a slot removes that projection; a replacement character receives a different UUID and cannot inherit the deleted identity.

The projection records the stable world/round ID, world mode, round number, public fields, official Battle Power, calculation time, and eligibility. Ranking and name-search indexes support bounded public queries. A new Seasonal or Blitz round receives a new stable world ID, so entries from completed rounds remain separated for future read-only archives.

## Battle Power and synchronization

The projection calls `IroncladItems.power(build)`, the same canonical engine used by the game. It does not accept Battle Power from a browser. Normal character saves, equipment/progression actions, character creation, deletion, and legacy-save normalization synchronize only the affected account/world roster after the authoritative save succeeds. Upserts and slot deletes are idempotent.

The initial category registry exposes only `battle_power`. Its metadata defines display name, direction, visibility, and tie breakers so future categories can be registered without hardcoding fake tabs in the UI.

## Backfill

Authorized administrators can run batched, repeatable reconciliation with:

```http
POST /api/admin/hall-of-fame/backfill
Content-Type: application/json

{"limit":50,"cursor":{"userId":"previous-user","worldId":"previous-world"}}
```

Start with `{ "limit": 50 }`, then submit each returned `nextCursor` until `done` is true. The endpoint requires administrator authentication, same-origin writes, reads at most 100 saves per call, skips malformed legacy records without modifying them, revision-guards identity persistence, and uses projection upserts to avoid duplicates. Retrying the same cursor is safe.

The protected `/admin/hall-of-fame` operations page runs this protocol automatically in 50-save batches. It displays total source saves, projected characters, per-world entry counts, and the last calculation time. An operator may pause after the current batch and safely restart the idempotent scan. The page does not expose save payloads or account identifiers.

## Security and performance

- The public API performs no authenticated/private API reuse and has no write method.
- World IDs, categories, page bounds, page sizes, and search length/control characters are validated before querying.
- All values are bound parameters. Search wildcard characters are escaped.
- Full save JSON and inventory data are never read by the public endpoint.
- The Top 500 cap, 25/50 row pages, indexed projection, and short public cache prevent unbounded reads. The current environment has no configured Cloudflare rate-limit binding; CDN caching and strict query limits are active, and a binding can be added later without changing the public response.
- Database errors return a generic `503` without SQL or private details.

## Tests

`node scripts/test-hall-of-fame.mjs` covers guest access, canonical BP updates, descending ordering, deterministic ties, multiple characters, world isolation, pagination, search, deletion, slot reuse, duplicate prevention, private-field exclusion, empty searches, input validation, safe database failures, administrator-only projection status, same-origin writes, and batched reconciliation. Existing regression suites and the production build must also pass before deployment.

## Remaining archive work

- **COMPLETE:** current active Seasonal, Blitz, and Eternal world rankings.
- **COMPLETE:** stable round separation and preservation-ready projection rows.
- **COMPLETE:** a read-only completed-round browser for preserved Seasonal and Blitz world IDs and their existing ranking projections.
- **COMPLETE:** round rollover atomically seals the final ranking entry count, and later backfills skip sealed worlds. No historical winners are fabricated.
- **DEPLOYED:** public robot profiles with deterministic world rank, a canonical Battle Power component breakdown, equipped items, equipment BP/affixes/gems, four allocated attributes, selected active/passive abilities, and a responsive combat-stat sheet. Current equipment builds use the same centralized Battle Power and derived-stat calculations in the Garage and public profile. Guest routing is explicitly allowed and covered by the session-gate regression suite. Historic profiles require an accessible matching saved character; otherwise ranking metadata remains visible.
- **PLANNED:** additional ranking categories.
