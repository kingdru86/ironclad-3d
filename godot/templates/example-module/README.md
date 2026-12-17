# __MODULE_NAME__

Describe what the module adds, which endpoints it serves and which events it publishes.

## Layout
| Path | Purpose |
|---|---|
| `manifest.json` | Identity, version, compatibility, dependencies, services, settings, migrations |
| `config.json` | Operator overrides for the settings declared in the manifest |
| `client/` | Client provider (UI slots, event subscriptions) |
| `server/` | Server provider (HTTP handler, storage) |
| `shared/` | Constants used by both sides |
| `migrations/` | One note or script per migration step id listed in the manifest |
| `assets/` | Module-owned art, audio and data |
| `tests/` | Tests that run the module alone |

## Rules
- Do not edit core files. Reach core only through the `context` dictionary (`services`, `events`, `config`, `data_dir`).
- Look services up with `context.services.get_service(name)` and handle `null`.
- Stored data is never deleted when the module is disabled or removed.
- Every change to stored data needs a new migration step id appended to `migrations`.
