# Ironclad 3D — New World

Godot 4 project: third-person survival PvPvE MMORPG and a modular social
platform. Work continues on `development`; `main` is the reviewed migration
baseline. Source history starts here without Robot Arena's browser application or
historical build binaries.

## Integrated visuals and PvE

This checkout combines Foundry West, player movement, replicated avatars and server-authoritative combat. Visit the South Paddock at (-24, 56) for the animated bay horse. The four training spawns around (9, -10) and (-8, -12) use the server combat defaults. Each northwest slot rolls a 25% chance for Carrion, including on respawn. The separate wildlife encounters are ambient and do not apply server damage. The combat safe-zone border follows server configuration.

The [motion module](godot/next/modules/actor-motion/README.md) contains the 75-joint player, Scrap Raider and Rust Hound. The [combat module](godot/next/modules/combat/README.md) owns Carrion. Use Tab to select an enemy, F or 1 to attack, and Esc to stop.

### Opening the combined checkout

Use Git with symlinks enabled. Both godot/next/modkit and godot/server/modkit must resolve to godot/shared/modkit. On Windows, enable Developer Mode and clone with git -c core.symlinks=true. Import the client before running headless script tests.

    godot --headless --path godot/next --import
    godot --headless --path godot/next --script modules/actor-motion/test.gd
    godot --headless --fixed-fps 60 --path godot/next --script modules/foundry-west/test.gd
    godot --headless --path godot/next --script tests/combat_client_test.gd
    godot --headless --path godot/server --script tests/combat_test.gd

## Projects

- `godot/next`: current 3D client, approved Community Hub, 15 themes, 12 supplied
  Zodiac images, modules, Windows and Android export settings.
- `godot/server`: independently runnable dedicated server, account API, credential
  hashing, sessions, optional MySQL adapter and account migration.
- `godot/shared`, `godot/plugins`: server contracts and existing reusable plugins.
- `docs`: current directives, migration evidence and preserved design references.

Use the installed Godot version **4.7.2** for the migrated baseline.

```
python tools/verify_migration.py
sh godot/build.sh server
HTTP_PORT=18080 PORT=17400 godot --headless --path godot/build/server
godot --path godot/next
```

On the login screen, configure the actual server URL. A phone's `127.0.0.1` is the
phone itself; use the server's reachable address. The 3D client and older gameplay
transport still have unfinished integration. See `godot/server/AUTH_STATUS.md`;
this migration does not make the full game or security roadmap complete.

## Database and deployment

Read `godot/server/storage/mysql/README.md`. Validate Compose configuration before
deployment. Native server and database configuration use secrets outside Git.
`godot/build-server.sh` retains the current image and one rollback image, scoped
to this repository's `ironclad-3d-server` images. The original repository's images
and deployments are unaffected. Stage a verified Godot executable as
`godot/build/godot` for container builds; it is intentionally excluded from Git.

## Client updates

See `updates/README.md`. A private GitHub repository cannot provide anonymous
download URLs to installed clients. The Godot server can distribute staged builds
through its public update endpoints; clients need no GitHub tokens. Configure TLS
before exposing the existing HTTP/authentication implementation publicly.

Compiled releases live outside source history. Build workflows keep current and
one previous artifact per platform. Runtime deployment must likewise retain only
current and previous validated packages. The initial migration has no previous
validated release in the new repository; one is created on the next validated build.

## Export

`godot/next/export_presets.cfg` preserves `Windows` and `Android` presets.
Install matching Godot export templates and Android SDK/JDK; keep signing material
outside Git. `sh godot/android.sh` exports the current 3D client. Windows builds
are available through the manual GitHub Actions workflow. See migration evidence
for exactly which builds and tests have been executed.
