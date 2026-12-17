# Ironclad 3D repository migration

Source snapshot: original `development/godot-core`, commit
`24052e21791e462b950aa1c3310571be01e6cf10`. No uncommitted source changes existed
when migration began; working files were copied rather than exporting only the
Git index. The original checkout and remote were not changed. New history has no
parent relationship to the original repository. `migration-inventory.json` records
source/destination hashes and the intentional changes inside existing project
directories (project icon setting, bootstrap updater configuration, updater URLs,
and optional server update delivery, plus two trailing-blank-line cleanups).

The empty private `kingdru86/ironclad-3d` repository already existed. It is used as
the destination; there was no existing source history to overwrite.

## Scope

Preserved `godot/next`, `godot/server`, `godot/shared`, `godot/plugins`, current
regression tests, MySQL schema and migrations, Docker configuration, export
presets, approved Community Hub, all 15 themes and 12 byte-identical Zodiac
images. All existing source files in those four directories were retained.
Historical class/progression/item/master design documentation is preserved under
`docs/design-reference` with its legacy implementation claims clearly separated.
The current master directive is in `docs/MASTER-DEVELOPMENT.md`.

Excluded browser source, its Node toolchain/database implementation, old
`godot/client` prototype, prototype-only test drivers, historical APK/PCK/ZIPs,
Git history, engine/SDK binaries, `.godot` caches, temporary files, credentials and
player saves. The shared grid/gameplay code remains because the current dedicated
server still depends on it. Removing it would break that application; completing
the 3D authoritative transport remains open gameplay work.

Source build paths remain `godot/next`, `godot/server`, and `res://` inside each
project. The existing `build.sh client` now builds the current 3D client rather
than the excluded prototype. Server staging supplies the shared/plugin paths as
before. Docker image names and labels are scoped to `ironclad-3d` so future cleanup
cannot delete the original repository's images.

## Verification executed

- Godot 4.7.2 source import/compilation for staged client and dedicated server.
- Static `res://` dependency audit of client and staged server; no missing literals.
- All seven migrated client test scripts: administration, 15 themes/12 headers,
  local-auth compatibility, module manager, feed, three-column social navigation,
  and content updater.
- Credential/session security regression suite with isolated storage.
- Existing dedicated server module/respawn/stall checks.
- Client headless startup smoke test.
- Four Docker image-retention tests, including failure/no-op and referenced images.
- Real MySQL Community Server 8.0.44 tests: transactional writes, unique account
  IDs, revision conflicts, rollback, restart, dump/restore, explicit import,
  optional adapter removal and outage behavior.
- Actual Godot HTTP registration, profile save, server restart, session restore
  and logout against MySQL.
- Private-source update endpoint test: manifest retrieval, 1 MiB streamed payload
  integrity and rejection of non-whitelisted file paths.
- Content pack export with generated SHA-256 manifest.
- Android debug APK export and `apksigner verify`. The missing project icon
  configuration found during export was corrected. No physical Android test was
  performed, and a debug build is not a production release.
- Base and MySQL Compose configuration validation. A new Docker image was not
  built or deployed in this storage-constrained environment.

The Windows export configuration and manual build workflow are preserved; a
Windows executable export/run was not executed locally because matching Windows
templates are not installed. This is distinct from the successful client source
compilation. Hosted workflow results are separate from these local checks.

## Updates and rollback

Private GitHub raw/release URLs cannot serve anonymous game clients. Update
manifests now come from the configured independent server, with optional full-URL
override. A whitelisted streaming service delivers operator-staged update files.
No client GitHub credentials are introduced. Previously installed clients pinned
to the old repository require a one-time replacement build.

The initial fresh history contains one verified source baseline. Current/previous
build retention is configured for future successful Docker builds and hosted
Windows/content artifacts. No obsolete or unverified original binaries are
relabelled as a validated rollback. Actual deployments must stage and retain their
own current and previous verified packages.

## Remaining development

Migration does not complete authentication/security, native secure device storage,
recovery, fine-grained permissions, full client/server gameplay synchronization,
social networking features or the MMORPG. The inherited local authentication
compatibility code/tests remain and must not be mistaken for a secure remote
login completion. Read `godot/server/AUTH_STATUS.md` before public deployment.
TLS/public-hosting approval and physical Windows/Android communication tests remain.
