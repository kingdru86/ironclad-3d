# Private-source client updates

Source repository: `https://github.com/kingdru86/ironclad-3d`, branch `development`.
No player client embeds a GitHub token or anonymously downloads private GitHub
assets. Existing installed clients that hardcode the old repository need a
one-time replacement build before they can use these migrated URLs.

The client asks the project setting `ironclad/update_manifest_url` first and, when
that fails (for example a GitHub release that does not exist yet), falls back to
`<configured account server>/v1/updates/manifest`. Choose an authenticated/trusted
publisher and HTTPS before public use: SHA-256 alone verifies file integrity,
not publisher identity. The existing development hash-bypass behavior is preserved
for compatibility and remains an open security issue.

Create a resource pack and relative manifest:

```
python tools/build_content.py --output work/update --version 0.2.0
```

Verify the pack and matching APK/client exports, then stage them outside source
control in `UPDATE_DIR` (Compose: `/data/updates/current`):

- `update.json`: generated manifest.
- `content.pck`: generated resource pack.
- `android.apk`: a validated signed Android build when distributing APK updates.
- `windows.zip`: a validated Windows package when distributing Windows builds.

Only these exact endpoints are served: `/v1/updates/manifest`,
`/v1/updates/content.pck`, `/v1/updates/android.apk`, `/v1/updates/windows.zip`.
The Godot server streams bounded chunks and never exposes arbitrary files.
Update endpoints are intentionally readable before login. Source, credentials and
player data must never be staged in the update directory.

The development workflow builds private GitHub artifacts. An operator downloads,
validates and stages them on their independent server; production deployment is
not automatic. Keep current and one previous validated directory. Rotate at a
controlled restart boundary, preserving the previous directory for rollback.
The APK installer still requires Android's consent. Windows binary installation
(`windows.zip`) remains unfinished; only content packs install themselves.

How a content pack is installed (`godot/next/scripts/update_service.gd`):

- A newer pack whose SHA-256 matches is saved as `user://updates/content-<version>.pck`;
  older packs are deleted.
- The game starts at `scenes/launcher.tscn`, which mounts that pack before the main
  scene loads, so the new scripts and scenes are the ones that run.
- Windows, Linux and macOS builds restart themselves right after installing. Android and
  web builds ask the player to close and reopen the game.
- If a launch with a new pack does not get as far as the main scene's first frame, the
  next launch removes the pack, runs the built-in content and skips that version.

## Automatic GitHub release updates (development)

`.github/workflows/android-release.yml` runs on every push to `development`. After
the regression suite passes it builds `content.pck` and `update.json`, and, when
signing secrets exist, a signed `Ironclad-New-World.apk`. Everything is published
to the rolling `dev-latest` GitHub release; the build before it is kept as
`dev-previous`. The client reads `ironclad/update_manifest_url` in
`godot/next/project.godot`, which points at
`https://github.com/kingdru86/ironclad-3d/releases/download/dev-latest/update.json`.
This works only while the repository is public; for a private repository use the
server-hosted flow above instead.

- Content changes (scripts, scenes, data) reach an installed client on its next
  launch with no reinstall. A new APK is needed only when the engine version,
  permissions or export settings change; the client then offers it and Android asks
  for install consent.
- The APK must always be signed with the same key. Repository secrets
  `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS` and `ANDROID_KEYSTORE_PASSWORD`
  hold it. Without them the workflow publishes the content pack only. Never commit
  the keystore; `.gitignore` already excludes `*.keystore`.
- Each APK gets `version/code` = the workflow run number so Android accepts it as an
  update. Content versions are `0.2.<run number>`.
- SHA-256 in the manifest checks integrity, not publisher identity; the existing
  development hash-bypass behaviour is unchanged and remains an open security item.
- The first end-to-end run has not been verified on a physical phone.
