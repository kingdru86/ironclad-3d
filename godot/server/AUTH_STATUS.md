# Priority 1: authentication and account persistence

Status: INCOMPLETE. This service is a development implementation, not an
internet-ready authentication deployment.

Implemented security foundation:

- PBKDF2-HMAC-SHA256 with 600,000 iterations and 128-bit random salts;
  successful legacy sign-in upgrades old SHA256 credentials.
- Cryptographic 256-bit bearer tokens; only token hashes stored by the server.
- Expiry and logout revocation persist across storage reloads. Predictable tokens
  from older builds require sign-in again; account records are preserved.
- Registration always assigns Player. OWNER_USERNAME no longer grants privileges
  to anyone who happens to register the configured name.
- Bounded connections/request sizes, malformed JSON/length rejection, and login
  attempt throttling. Password derivation currently blocks the Godot main loop;
  worker scheduling remains required before concurrent/public deployment.
- Client request queue preserves consecutive profile/friends/character requests;
  unauthorized responses clear the local session and expose server errors.
- Corrupt account files prevent startup instead of silently resetting accounts.
- MySQL storage adapter with normalized account rows, database uniqueness,
  transactional snapshot writes and optimistic revision checks. An explicit import
  preserves the server's legacy JSON file. Database failure rejects API requests
  instead of creating local accounts or silently selecting another backend.

MySQL integration tests ran against Community Server 8.0.44: transactions, unique
IDs, stale writers, rollback, restart, dump/restore, import, outage, and actual HTTP
registration/profile/session/logout across a Godot server restart. See
`storage/mysql/README.md` for setup and the repeatable test runner.

Executed regression suite:

```
AUTH_TEST_DIR=/absolute/path/to/empty/test-directory godot --headless \
  --path godot/server --script tests/auth_test.gd
```

Uses isolated storage. Verifies the KDF against Python hashlib, credential rejection,
registration, privilege injection rejection, token hashing, empty/expired/revoked
session denial, repository reloads, duplicate accounts, throttle, and corrupt data.

Remaining acceptance gates before Priority 1 is complete:

- Production database scaling: replace snapshot transactions and blocking CLI
  execution with incremental asynchronous operations. The optional MySQL Compose
  configuration is validated but its image build/deployment still needs testing.
  Storage is MySQL only when explicitly configured; JSON is the development default.
- TLS transport and certificate verification for actual phone/PC connections.
  Current HTTP must remain on a trusted isolated development network.
- Move expensive password verification off the game loop and add bounded global,
  connection/IP and registration abuse controls.
- Multiple device sessions, password changes, account recovery, secure device token
  storage/biometric binding, configurable remember-device semantics.
- Full client flow wiring, removal of local-auth bypasses, remote endpoint settings,
  Windows/Android integration and restart/reconnect testing.
- Validate optional-module independence and persistence write failures.

Do not describe this priority as complete based on parsing or these tests alone.

## Account security (priority 1)

Endpoints: `register`, `login`, `recover`, `session`, `logout`, `logout_all`, `sessions`, `sessions/revoke`, `password`, `recovery/regenerate` under `/v1/auth/`.

- Up to 10 device sessions per account; each is listed and revocable. Changing the password signs out other devices.
- 8 single-use recovery codes are issued at registration (shown once, stored only as hashes). Regenerating needs the password.
- Password hashing (PBKDF2, 600k) runs on worker threads, so the server keeps answering other requests while a login hashes.
- Rate limits: login per IP, per user and per IP+user; registration per IP and global; recovery and password changes per IP/user.
- Environment: `TLS_CERT` and `TLS_KEY` enable HTTPS. On their own they make `HTTP_PORT` HTTPS-only. Add `HTTPS_PORT` to serve both at once: plain HTTP on `HTTP_PORT` and HTTPS on `HTTPS_PORT`, from the same server and data. `HTTPS_PORT` without a certificate and key, or equal to `HTTP_PORT`, stops the server. Plain HTTP sends passwords and session tokens unencrypted, so keep that port on a trusted network (the client warns when an `http://` server is not local or private). `TRUST_PROXY=1` trusts the last `X-Forwarded-For` hop; `REGISTER_LIMIT_PER_HOUR` sets the per-IP registration limit.
- Wrong passwords on authenticated endpoints return 403 (401 means the session is invalid).

Not done yet: scalable MySQL storage (it is still snapshot based), a native secure keystore or biometric plugin for device tokens, and Windows to Android testing. TLS must be turned on by the operator.

## Server permissions (priority 2)

Levels: 40 Administrator, 30 Moderator, 20 Staff, 10 Player. 15, 25 and 35 are reserved and cannot be assigned. The server decides everything from the level and permission data it stores; nothing a client sends (body fields, headers) is ever read as a level or permission.

A permission is allowed when it is known, the account has no `deny` for it, and the account either has a `grant` for it or its level meets the minimum. Defaults (`godot/server/permissions.gd`):

| Permission | Minimum level |
| --- | --- |
| `accounts.read` | 20 |
| `audit.read`, `reports.review`, `content.moderate` | 30 |
| `accounts.set_level`, `permissions.manage`, `server.manage` | 40 |

`accounts.set_level` and `permissions.manage` are locked to administrators: they cannot be granted, denied or reconfigured, so the system cannot lock itself out or be talked into escalating.

Endpoints: `GET /v1/permissions` (your own level and permissions; administrators also get the catalogue), `GET /v1/admin/accounts`, `GET /v1/admin/audit?limit=N`, `POST /v1/admin/account/level`, `POST /v1/admin/account/permissions` (`grant`, `deny` or `clear` one permission on another account; never your own).

Audit log: `audit.jsonl` in the data directory, one JSON line per administrative action (who, what, target, before/after, address), rotated at 5 MB with one previous file kept. Refused attempts are logged too, at most 5 an hour per account. A change that cannot be audited is not applied. It never contains passwords or tokens.

Environment:
- `BOOTSTRAP_ADMIN=alice,bob` promotes those existing accounts to administrator when the server starts. Register in the app first, then restart. It is not done at registration, because on a public server anyone could claim the name first.
- `PERMISSIONS_FILE=/path/policy.json` with `{"audit.read": 20}` changes the minimum level of unlocked permissions. An invalid file stops the server.

Tests: `godot/server/tests/permissions_test.gd` and `tools/test_permissions_http.py`.

## Profiles, privacy and pictures (priority 3)

Editable fields (`POST /v1/profile`, partial updates): `display_name` (32), `status` (80), `bio` (500, line breaks allowed) and `privacy`. Control characters are removed, wrong types and over-long text get a 400 with the reason, and a client can never set a level or permission through this route. Existing accounts are trimmed to these limits when the server loads them.

Privacy is `public`, `friends` (mutual friends only) or `private` (only you). The owner and anyone holding `content.moderate` can always see a profile. One server rule, `_can_view_profile`, is used for direct lookups, friend and request lists, the staff account list and is handed to modules, so nothing leaks around it. A hidden profile shows only a card (`username`, `user_id`, `rank`, `restricted: true`). Numeric levels are only in your own account and staff views.

Pictures are an optional module, `modules/profile-media` (client twin `godot/next/modules/profile-media`). Uploads must be PNG or JPEG, are refused before decoding if over 4096 or under 32 pixels, are cropped and resized (portrait 256x256 PNG, cover 1200x400 JPEG), and are stored re-encoded, which drops camera metadata such as location. 12 uploads an hour and 120 reads a minute per account. Reading follows the profile privacy rule; the `profile-avatars` portrait lookup does too.

Tests: `godot/server/tests/auth_sessions_test.gd`, `tools/test_profile_http.py` (needs Pillow) and the client probe `godot/next/tests/profile_flow_probe.gd`.

Not verified: the native file picker on Android (the code uses Godot's native dialog; I could not run it on a phone).

## Server structure and modules (architecture phase)
`auth_http.gd` is now a composition root; the work is done by services in `core/`
(see docs/MODULE-ARCHITECTURE.md). Optional modules are hosted by `module_service.gd`:
a failing, incompatible or removed module is reported and skipped and never stops the
server. `GET /v1/modules` lists them; `GET/POST /v1/admin/modules` (permission
`server.manage`) shows reasons and switches modules, audited and persisted in
`modules_state.json`. `MODULE_CONFIG` supplies per-module settings.
Hardening found during this phase: empty passwords no longer reach the hash routine
(unauthenticated CPU and log-flood), credential fields must be real strings, modules
cannot claim core routes or share core rate buckets, module replies are validated,
invalid session tokens are rate limited, characters have limits.

## Realtime channel and shared world (world-network)

Core: `core/realtime_service.gd`, offered to modules as the service `core.realtime`. One UDP
port (ENet) for fast, frequent messages; modules register a named channel and own what its
messages mean. The core does sign-in (the first packet must carry a valid session token,
within 5 s), re-checks the session every 30 s (signing out or revoking a device disconnects
it), caps packets at 1 KB and peers at 60 messages per second (dropped above, disconnected
at 3x), and rate limits sign-in attempts per address.
- `REALTIME_PORT` (blank or 0 = off; compose default 7410). With `TLS_CERT`/`TLS_KEY` the
  port uses DTLS with the same certificate as HTTPS, so traffic and tokens are encrypted.
  Without a certificate it stays off unless `REALTIME_ALLOW_PLAIN=1` (unencrypted; for a
  trusted LAN or tests only). `REALTIME_MAX_PEERS` (default 256).
- Forward the UDP port (not TCP) on the router to play over mobile data.

Optional module `world-network` (server and client): players who enter the game join one
shared world and see each other's characters move. The server is the authority: a reported
position is accepted only inside the world bounds and no faster than the run speed (7 m/s,
x1.3 tolerance, plus 1.5 m slack) since the last accepted one; otherwise the client is sent
back. Each character's position is saved every 30 s and on leaving, and is where it
appears next time. One account is in the world once; a second sign-in replaces the first.
`GET /v1/world/endpoint` tells clients the port and whether it is encrypted. Settings are in
its manifest (`MODULE_CONFIG`). Blocking hides social content, not avatars in the world.
Interim until a character module exists: the client picks the account's newest character
of the chosen class and creates one (named after the profile's display name) if there is none.
Tests: `godot/server/tests/world_network_test.gd` (real UDP, in-process server) and the live
client probe `godot/next/tests/world_link_probe.gd` (HTTPS + DTLS against a running server).
Not verified: two real devices (PC and phone) over the internet; collision and terrain are
not checked by the server yet (only speed and bounds).

## P4 – friends and presence

Core (always on, because privacy must hold with every module off):
- `POST /v1/friends/cancel|remove|block|unblock`; `GET /v1/friends` also returns `outgoing` and `blocked`.
- A block ends the friendship and pending requests both ways. The blocked player gets the same
  "Player not found." as for an unknown ID and the same 403 as for a private profile, so a block
  cannot be detected. Moderators can still view profiles. Optional modules ask `core.api.is_blocked`.
- Limits: 30 requests per hour per player, 50 pending per target, 500 friends, 200 blocks.
- Profile views no longer carry `online` for ordinary players (it ignored invisible mode).
- `outgoing` is derived by scanning accounts (O(accounts)); see STORAGE-STRATEGY.md for the index to add with the SQL store.

Optional module `presence` (`/v1/presence/heartbeat`, `/v1/presence/friends`): in memory only, 120 s TTL,
states online/away/invisible, friends only, never across a block. Removing it loses nothing but the dots.
Tests: `tools/test_friends_http.py`.

## P5 – messenger (optional module `messenger`)

`/v1/messages/conversations|thread|send|delete|report|reports`. Sending needs a current friendship; after
unfriending, both players can still read the history. A block in either direction hides the conversation and
rejects every action. One document per conversation; reports keep a copy of the text. Limits: 1000
characters, 20 sends/minute, 300/hour, 500 messages per conversation, 10 reports/hour. Text with control
characters or text-direction overrides is rejected. Tests: `tools/test_messenger_http.py`.

## P6 – posts (optional module `activity-center`)

Edit, delete, replies, comment delete, reports and moderator resolution (`content.moderate`). Per-player
hourly limits on posting, editing, commenting, reacting, reporting and deleting. At most 300 screenshots are kept.
After a saved change it publishes `activity.commented` and `activity.reacted`. Tests: `tools/test_posts_http.py`.

## Pop-out messenger and chat rooms (optional module `chatrooms`, client `messenger`)

Rooms under `/v1/rooms/`: four official rooms plus player rooms; members expire 45 seconds after their
last poll; owners and moderators manage a room; blocks hide messages and members. Messages and members
are in memory only. Limits: joins, polls, management actions, messages, room creation, rooms per player.
Tests: `tools/test_chatrooms_http.py`, `godot/next/tests/messenger_windows_test.gd`.

## P7 – notifications (optional module `notifications`)

`GET /v1/notifications/list`, `POST /v1/notifications/read|clear|settings`. The module only listens to events
(`friends.requested`, `friends.accepted`, `messenger.sent`, `activity.commented`, `activity.reacted`) and to
`notify.send` {to, kind, text, target} from other modules (kinds `system`, `group`, `event` only).
Messages from one friend and reactions from one player to one post update a single entry. A player can mute
kinds. Nothing is created for yourself or across a block. The newest 100 entries are kept (`max_per_player`).
Client: a floating ALERTS button with the list; the dashboard's Notifications button opens it.
Tests: `tools/test_notifications_http.py`, `godot/next/tests/notifications_bell_test.gd`.

## P7 – showcase, groups, events, library (four optional modules)

- `showcase` (`/v1/showcase/view|save|modes`): one chosen character per player (name and class only, never gameplay
  data), tagline, up to 5 highlights, visibility public/friends/private. Hidden showcases answer like missing ones;
  blocks and private profiles hide it. Display modes come from the module config `modes` (default `standard`).
  **The three owner-approved Showcase display modes are not in the repository.** Only `standard` is built; attach the
  approved designs and the other two are added as config plus a layout, with no change to this module's rules.
- `groups` (`/v1/groups/list|detail|create|join|leave|invite|remove|describe|delete`): public or invite-only groups,
  owner tools, caps (3 owned, 10 joined, 50 members), invitations arrive as notifications, moderators can delete.
- `events` (`/v1/events/list|create|answer|cancel`): public or friends-only events one minute to one year ahead,
  going/maybe/no, the creator is told who is going, ended events are deleted after six hours, 5 upcoming per player.
- `library` (`/v1/library/mine|add|remove|favorite|collection/save|collection/delete`): registered games (module config
  `catalog`), favourites and named collections, private to the player.
- `core.api.characters_of(username)` exposes name and class only.
Client: dashboard pages Groups, Events and Collections (generic `show_module_page`, `scripts/module_page.gd` base) and a
Showcase card on profiles (slot `profile.showcase`). Tests: `tools/test_p7_modules_http.py`, `godot/next/tests/module_pages_test.gd`.

## P8 headers and P9 staff console

- **P8 headers:** the 12 zodiac header images are chosen separately from the interface theme (Settings > Header artwork). Choosing a header changes only the artwork, an unknown header id is refused, and the artwork fades in when the dashboard opens. Missing artwork leaves the header empty instead of failing. Not built: animated or per-user custom headers.
- **P9 staff console:** the client module `staff-console` (Settings > STAFF CONSOLE, shown only to accounts holding a staff permission) lists accounts with a name search and level buttons, the audit log, message and post reports (post reports can be dismissed or have the content removed) and module on/off. It adds no server routes; the existing server checks every permission and writes the audit log. Not built: resolving message reports, custom ranks, per-permission editing in the page.
- **P10:** not complete. Nothing has been tested on a real Android phone or against a live server with two real clients.

## Gap fixes after P9

- The messenger conversation list shows the viewer's 100 most recently active conversations (the index keeps peers in order of last activity), so a long friend list no longer loads every conversation. The unread total counts only those.
- Message reports can be closed: `POST /v1/messages/reports/resolve` (needs `content.moderate`). The message itself is not changed. Reports now carry an `id` in the list.
- The chat window has a report reason picker (Harassment, Spam, Scam or phishing, Inappropriate content, Other).
- The staff console can grant, deny or clear the five grantable permissions on an account.
- Not changed: `outgoing_of` still scans every account when the friends screen opens (requests are stored on the recipient and a second index would have to stay in step with every change). Custom rank names are not built; levels 15, 25 and 35 stay reserved for them.

## Performance guard (client module)

`performance-guard` adds your MobileFPSGuard to the app: it raises the mesh LOD threshold when the frame rate nears 30 and lowers it again at 52 or more, never below the limit chosen from the device's RAM, CPU cores and GPU. Changes from the version supplied: unknown memory (the engine returns -1) counts as a mid-range device instead of low end; it restores the frame cap, LOD threshold and only the nodes it hid or thinned when the module is turned off; the tier logic can be driven by `react_to_fps()` for tests. Not verified: real frame rates on a phone (the thresholds are the ones supplied, untuned) and whether the 3D game scene uses mesh LOD at all.

## Modernisation for slow networks and phones

- **Server:** JSON replies of 1 KB or more are gzip-compressed when the request sends `Accept-Encoding: gzip` (every Godot client does); small replies and other clients get plain JSON. `tools/test_gzip_http.py` checks the content is identical.
- **Client network:** reads (GET) that fail to connect or time out are retried up to twice with a growing wait; writes are never retried, because they may already have happened.
- **Client screen:** the community dashboard's page margins include the phone's safe area (camera cut-out, rounded corners, gesture bar), capped at a quarter of the screen.
- **Client power:** modules tick once a second while the app is in the background.
- **Not done:** no real-device measurements; touch-target size review; load-time and cache work for large art.
