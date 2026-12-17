# Ironclad 3D — New World

Private Godot 4 project: third-person survival PvPvE MMORPG and a modular social
platform. Work continues on `development`; `main` is the reviewed migration
baseline. Source history starts here without Robot Arena's browser application or
historical build binaries.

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
