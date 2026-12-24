# Community Dashboard 1.4.0

Client module: `community-dashboard`, requiring `core-social` and `zodiac-themes`.
It registers `social.shell`, `social.activity`, and `social.preferences` through
the core module manager's UI factory contract. All community routes render the
same top bar/navigation/three-column shell. When the app passes its game style
(`context.style`) the shell uses the in-game iron look: the menu backdrop art, iron
panels and plates, the game logo, and RETURN TO GAME while a character is in play
(`context.return_to_game`). Without it the zodiac theme colours are used. Theme
changes replace resources and tokens, never the layout. The optional `profile-avatars` module contributes portrait
widgets through separate UI slots; disabling it leaves a neutral initial fallback.

The approved Aries reference drives spacing, dark panels, rounded chrome, compact
composer, chronological activity cards, left navigation and right friends.
`config.json` provides branding and game display name; `ironclad/brand_name` can
override the community brand. The existing messenger route is preserved; this
change does not finish its previously incomplete real-time delivery service.

Below a 540px logical three-column width, the column viewport pans horizontally
instead of overlapping controls or hiding a column. At 591px portrait and desktop
sizes all three columns fit. Individual rails/content scroll vertically. The zodiac
header banners are not shown in 1.1.0 (they took half the screen); the zodiac-themes
module keeps the artwork for a later, smaller use.

Activity data comes only from authenticated server requests. No fabricated friends,
achievements or announcements are seeded into production. The capture script uses
explicit isolated preview fixtures and marks its footer `Preview data`.
The client polls while the activity view is open every 15 seconds. Filters are
All/Friends/Games/Posts. Personal posts, flat comments, toggleable reactions and PNG
screenshots are supported. Screenshots are limited to 512 KiB and 2048×2048 pixels;
the native picker is portable but physical Android/iOS picker behavior still needs
device verification. JPEG/video, nested comment replies, reposts/sharing others'
posts, moderation, pagination UI and real-time push transport remain future work.

Achievement, PvP, rare-item, pet, guild and progression types are accepted only
through the server module's trusted `record_activity` interface. They are not
client-authored accomplishments. Automatic sharing defaults off and honors the
account owner's Friends/Public preference. The game systems must connect their
validated events to that interface as those gameplay modules become functional.

## Server companion

`godot/server/modules/activity-center` is independently configured in the HTTP
module catalog. Disable it by removing its catalog entry, or disable all optional
HTTP modules with `HTTP_MODULE_CATALOG=""`; core authentication remains available.
Disabled modules preserve their stored data. An enabled missing/invalid module
fails startup instead of silently resetting its state.

The core passes authenticated identity and trusted friend membership to handlers.
The module cannot trust author/kind/user_level supplied in a post body. Unauthorized
read/comment/reaction/image requests return 404. Only authenticated users can reach
the routes. State version 1 is owned by namespace `activity-center`, key `feed`.

The core document-store interface uses MySQL when account storage is MySQL, with
optimistic revision checks and migration `002_module_documents.sql`. Existing
databases must apply that migration before enabling these modules. In isolated JSON
development mode it atomically writes `/data/modules/activity-center/feed.json`.
There is no silent MySQL-to-file fallback. Snapshot/CLI persistence is synchronous;
this remains a development-scale implementation, not a production concurrency claim.

## Verification

- `tests/community_dashboard_test.gd`: all 15 themes × 3 sizes, no overlapping
  columns, disable/re-enable baseline and dependency checks.
- `tests/theme_catalog_test.gd`: official metadata, 15 free themes, contrast and
  independent persisted headers.
- `godot/server/tests/activity_module_test.gd`: privacy, filters, posts, comments,
  reactions, media validation, opt-in and trusted-event boundaries, restart.
- `python tools/test_community_http.py`: independent sessions, friendship-dependent
  visibility, a 160 KiB PNG, ownership, restart and optional module disable/re-enable.
- MySQL integration runner: module documents and actual HTTP feed/avatar persistence
  across server restart without JSON fallback.

Run `python tools/verify_migration.py` plus the HTTP integration tests. Godot-only
tests need isolated `AUTH_TEST_DIR`/`XDG_DATA_HOME` values. Native screenshots are
captured with `godot/next/tests/dashboard_capture.gd`, not a browser mockup.

Fonts: bundled DejaVu Sans/DejaVu Sans Bold, license in `fonts/LICENSE.txt`.
SVG interface icons are original vector drawings. The generic hooded portrait is
original generated artwork; account portrait choices live in the separate avatar pack.

## 1.2.0

- Every panel uses the game's window frame (`game_style.window_style`) in the iron look.
- The top bar has **✕**: it returns to the game, or to character select before playing
  (`context.close`). Multiplayer sign-in now goes to character select; the community opens
  from SOCIAL in game.
- Home: an **ACTIVITY** feed in the iron look, a "Share my game milestones" toggle (levels,
  rebirths, guilds; off by default), milestone cards with their title and kind.
- Right rail: friends in game and online first, with a count.
- The games list, My Games and Collections are gone from the community: the game starts at
  character select. The game collections module (`library`) was removed from the game and kept
  on the branch `archive/game-collections`.
Tests: `tests/community_home_test.gd`.

## 1.3.0

- Each kind of card has its own coloured edge and label (LEVEL, RARE FIND, GUILD, PVP, BOSS,
  BATTLE PET, TERRITORY, EVENT, SHARED, OFFICIAL); pinned announcements say PINNED.
- The author's portrait and name open their profile; a guild name opens the author's profile
  (guild pages come with search).
- Rare finds show the item's artwork (the `items.icon` slot) in a rarity-coloured frame;
  PvP cards show the opponent and result; shares show the original inside.
- SHARE on any card you can see (not on shares or Only me posts). Screenshots enlarge on tap.
- Posts can be Friends, Public or Only me. Under "Share my game milestones", each kind can be
  switched on or off.
- Staff (`content.moderate`) get an announcement line (title, Pin, ANNOUNCE) and PIN/UNPIN.
Tests: `tests/activity_feed_test.gd`.

## 1.4.0

The right rail (`friends_rail.gd`):
- **Find player** by name or User ID (opens their profile).
- **REQUESTS**: incoming friend requests with ✓ accept and ✕ refuse.
- Friends in game first (with character and world when shown), then online, away, busy and
  offline. Each has a **⋯** menu: View profile, Message, and actions other modules offer through
  `friend.action.*` slots (`{username}` → `[[label, Callable]]`), such as Invite to party / Join party.
- Then the panels modules add through `hub.rail.*` slots, in this order: party, events, server,
  featured, then any others by name. This module adds **HIGHLIGHTS** (`hub.rail.highlights`).
  Panels are built with the core helper `scripts/screens/rail_section.gd` (one server route per panel).
Context gains `ui_slots`, `message_friend` and `respond_request`.
Tests: `tests/hub_rail_test.gd`.

## 1.5.0 (Phase 4: header and account)

- The chosen zodiac header as a slim strip pinned above the top bar on every page (the art pack's
  2560 x 240 `artwork/strips/`, shown whole at its own shape: about 120 px tall on a 1280-wide
  window, never cropped or stretched). A header with no strip falls back to the whole banner at
  the top of Home. Tapping either opens Settings. (`appearance.strip_path()`; the strips'
  preview sheet is left out of the app build.)
- Unread counts on the messenger and notification buttons and on Friends (requests), refreshed
  every 5 s from the context's `counts` callable (`hub.count.NOTIFICATIONS` slot, the messenger's
  unread total, incoming requests).
- The account menu (your name ▾): View profile, Privacy, your status (from the presence module's
  `account.status` slot), Settings, Sign out.
- ⌕ opens the SEARCH page (`page.search`, from the search module).
- Settings gains Appearance: the theme and the header banner, each chosen on its own.
Tests: `tests/hub_header_test.gd`.
