# Module architecture

Goal: a small, stable core plus independently developed modules that can be installed, enabled, disabled, updated and removed without editing core files and without damaging player data.

## Layers

```
godot/shared/modkit/     shared kernel (client and server run the same code)
godot/server/core/       server core, split by responsibility
godot/server/modules/    optional server modules (+ catalog.json)
godot/next/scripts/      client shell and screens
godot/next/modules/      optional client modules (+ modules.json)
godot/templates/         starting point for new modules
tools/modules.py         validate / install / remove / enable / disable
tools/new_module.py      scaffold a module from the template
```

`godot/next/modkit` and `godot/server/modkit` are symlinks to `godot/shared/modkit`, so there is one copy of the kernel. `godot/build.sh` copies the real files into each build.

## The kernel (`godot/shared/modkit`)

| File | Responsibility |
|---|---|
| `semver.gd` | versions `1.2.3` and constraints (`^1.2.0`, `~1.2.0`, `>=1.0.0,<2.0.0`, `*`) |
| `manifest.gd` | manifest schema v2, plus a reader for the two older dialects |
| `host.gd` | dependency resolution and lifecycle |
| `services.gd` | service registry: modules publish and look up named capabilities |
| `events.gd` | topic events with wildcards and per-module cleanup |
| `config.gd` | module settings: manifest defaults plus operator overrides, type checked |
| `state_store.gd` | persisted operator switches, installed version and applied migrations |

### Manifest v2

```json
{
  "manifest_version": 2,
  "id": "friends",
  "name": "Friends",
  "version": "1.2.0",
  "core_api": {"min": 1, "max": 1},
  "requires": {"profile-media": "^1.0.0"},
  "optional": {"presence": "^1.0.0"},
  "conflicts": [],
  "provides": ["friends.graph"],
  "uses": ["core.api"],
  "client_entrypoint": "res://modules/friends/provider.gd",
  "server_entrypoint": "res://modules/friends/server.gd",
  "routes": {"prefix": "/v1/friends/", "max_request_bytes": 60000},
  "remote": {"friends": "^1.0.0"},
  "config": {"defaults": {"limit": 200}, "schema": {"limit": "int"}},
  "migrations": ["001_init", "002_index"],
  "migration_namespace": "friends"
}
```

Older manifests (`dependencies`, `core_api_min/max`, `route_prefix`, ...) are read unchanged. Invalid manifests never raise: the module is recorded as `failed` with the reasons.

### Lifecycle

States: `registered`, `enabled`, `disabled` (operator choice, persisted), `blocked` (a requirement is not met), `failed` (bad configuration, migration or start).

* **Resolve.** Dependencies start first, alphabetically otherwise. Checked: core API range, `requires` (present, version satisfied, enabled), `optional` (only checked when present), `conflicts`, and `remote` (the other side's modules).
* **Start.** Configuration is validated, pending migrations run once each (recorded after success), `module_start(context)` runs, and every service named in `provides` must be registered or the module fails.
* **Failure is local.** A failing module marks only itself and its dependents; every other module keeps running and the server still starts. `/v1/admin/modules` shows the reason.
* **Stop.** `module_stop(context)` runs, then all of the module's services and event subscriptions are removed.
* **Disable.** Stops the module; modules that require it become `blocked`, not `disabled`, so enabling it again brings them back.
* **Remove.** Taking a module out of the catalog stops it and keeps its data and bookkeeping. Putting it back resumes where it left off.
* **Downgrade guard.** Older code refuses to start on data written by a newer version of the module.

Provider hooks (all optional): `module_migrate(step, context)`, `module_start(context)`, `module_stop(context)`, and for the server `handle(method, endpoint, body, context)`. `context` has `id, manifest, config, services, events, data_dir, base_dir`. Older providers (`initialize(path, store)`, `module_enable(manager)`) keep working through adapters.

## Server

`auth_http.gd` is only a composition root. Services live in `godot/server/core/`:

| Service | Responsibility |
|---|---|
| `http_server` | sockets, TLS, parsing, size and time limits, worker jobs, replies |
| `http_router` | endpoint to service mapping; modules are reached by URL prefix |
| `auth_service` | register, login, recovery, password change, session list |
| `session_service` | session tokens |
| `password_service` | hashing and password policy |
| `profile_service` | profiles and the single visibility rule |
| `friends_service` | the friend relationship |
| `character_service` | characters |
| `admin_service` | staff tools, audit trail, module switch |
| `account_store` | persistence (JSON file or database repository) |
| `rate_limiter`, `request_fields` | abuse counters, typed request reading |
| `module_api` | the small surface modules may use (`core.api` service) |
| `realtime_service` | one UDP (DTLS when TLS is set) channel for fast module messages, with sign-in and limits (`core.realtime` service; modules register a named channel) |

`module_service.gd` hosts the optional modules. Each module declares a route prefix; the router forwards `/v1/<prefix>...` to it, so adding a module never edits the router. If a module is disabled, missing or failed its routes answer `404` with `{"module": id}` and nothing else is affected.

Public: `GET /v1/modules` (ids, versions, states). Staff (`server.manage`): `GET /v1/admin/modules` (with reasons), `POST /v1/admin/modules {"id","enabled"}` (audited, persisted).

### Events the core announces
`account.registered`, `account.signed_in`, `profile.updated`, `friends.requested`, `friends.accepted`. Payloads carry public identifiers only, never tokens or secrets. Modules subscribe in `module_start` with `context.events.subscribe(context.id, "friends.*", handler)`.

### Settings
`MODULE_CONFIG=/path/modules.json` holds `{"module-id": {"setting": value}}` and survives module updates. Unknown or wrongly typed settings stop that module only. `HTTP_MODULE_CATALOG` selects the catalog file (an empty value runs no modules).

## Client

`ModuleManager` keeps its API and runs on the kernel. Client modules declare `remote` requirements; after the app reads `GET /v1/modules` it calls `apply_server_report`, and any client module whose server counterpart is missing or incompatible is blocked and its UI slots disappear (`build_ui` returns `null`). When the server is unreachable nothing is blocked.

`bootstrap.gd` is the app shell; its screens live in `scripts/screens/` (`ui_kit`, `world_builder`, `auth_screens`, `social_screens`, `game_screens`) and share the shell's state. The shell keeps one-line methods for each screen so callers and tests are unaffected.

## Operating modules

```
python3 tools/modules.py validate                       # run before every commit and deployment
python3 tools/modules.py list --data-dir "$DATA_DIR"
python3 tools/modules.py install ./my-module            # copies and registers it
python3 tools/modules.py disable profile-media --data-dir "$DATA_DIR"
python3 tools/modules.py remove profile-media           # unregisters; files and data stay
python3 tools/modules.py remove profile-media --purge-data --data-dir "$DATA_DIR" --yes   # deletes that module's data only
```

Restart procedure: server `docker compose restart` (or restart the process); the host re-reads the catalog, applies pending migrations and starts what can start. Clients pick changes up on the next launch. Database-backed module documents are not deleted by `--purge-data`; delete the module's namespace rows manually (see `STORAGE-STRATEGY.md`).

Updating a module = replace its folder and bump `version`; new migration ids are applied once at the next start. A module's data is never removed by disabling or removing it.

## Writing a new module
1. `python3 tools/new_module.py my-module` (creates the standard layout on both sides and registers it).
2. Edit `manifest.json`; implement `server.gd` / `provider.gd`.
3. Use only `context` (`services`, `events`, `config`, `data_dir`) and the `core.api` service. Look services up with `get_service(name)` and handle `null`.
4. Add tests under `tests/`; `python3 tools/modules.py validate`.

## Tests
* `modkit/tests/modkit_test.gd`: kernel unit tests (versions, manifests, events, services, lifecycle, failures, migrations, removal and restore, client/server compatibility).
* `server/tests/core_services_test.gd`: each core service on its own.
* `tools/test_module_independence.py`: a real server with modules disabled, removed, restored, broken and orphaned.
* `next/tests/module_independence_test.gd`, `screens_smoke_test.gd`: client side.
* `tools/test_modules_cli.py`: the module CLI and its data-protection refusals.
