# Dashboard / Zodiac / Portrait milestone

The approved Aries dashboard is the master layout. The owner additionally approved
wider outpainted artwork, a left-shifted Zodiac grouping, and selectable female
portraits plus a universal default. Source art and all existing player data are
preserved. No production deployment or build cleanup of databases/artwork occurred.

Implementation is split into independent client modules `zodiac-themes`,
`community-dashboard`, `profile-avatars`, and independent server activity/avatar
providers. Core additions are reusable UI factory registration/lifecycle and
namespaced module document storage. Branding is configuration, not a per-theme UI.

The dashboard has shared header/nav/three columns on every community route.
Activity data is persisted by the server, with explicit privacy and opt-in automatic
sharing. Personal posts, PNG screenshots, flat comments and reactions are working.
Accomplishment types have a trusted publisher interface; real game modules must
emit verified events. No achievements/friends are fabricated in production.
Screenshot helpers deliberately contain labelled preview data for visual review.

The portrait picker is account-backed. There are three female options, one masculine
option and the gender-neutral default. The new wide headers preserve their full
nameplates and use the official gemstone definitions. The source Zodiac `.webp`
files remain byte-identical to the migration baseline.

MySQL deployments require `002_module_documents.sql` in addition to the original
account schema. The optional module state uses that database through a core storage
interface, with optimistic revisions; it does not access another module's tables.
JSON development mode remains independently testable. Disable preserves owned data.

Verification and limitations are detailed in each module README. Existing account
security gaps remain tracked in `godot/server/AUTH_STATUS.md`; this milestone does
not finish recovery, secure device storage, TLS/public hosting or the MMORPG.
The existing messenger route remains available; its old local message prototype
has not been presented as completed cross-device messaging. Nested replies,
reposts, moderation, JPEG/video, production feed pagination/scaling and physical
Windows/Android/iOS tests remain open. Default animated artwork is not included.

Build retention remains current plus one previous validated build. New source art
is source content, not a disposable build artifact. Compiled packages and caches
remain excluded from Git.

Executed validation: nine client regression scripts (including all 15 themes and
45 responsive layout combinations), server account and activity tests, core
module/respawn tests, four image-retention tests, independent-session HTTP activity/
avatar tests, and MySQL 8.0.44 schema/backup/import/revision/restart/outage tests.
MySQL-backed feed and portrait selections survived the actual server restart.
Native Godot screenshots were captured at 591×1280 and 1280×960; their sample
activity is labelled preview data. Build source checks include both client/server.
The export presets now explicitly include JSON catalogs and font license text,
while excluding test/debug scripts from client exports. No production deployment,
Windows native executable run, iOS run or physical Android test is claimed.

The current content pack was exported and loaded in an isolated Godot project:
all JSON catalogs, theme/header/avatar resources and the font license are present;
preview/debug scripts are excluded. The previous validated content pack is retained
in the separate rollback slot. A real Godot HTTP client also verified account
registration, queued profile/friend/feed requests, publishing, avatar choice and
logout against the independent server.
