# Coordination (humans, Claude and Codex)

Several agents may work in this repository. These rules keep their changes from colliding.

## Branches
- `main` is never edited. `development` receives work only through pull requests.
- Every feature gets its own branch named `feature/<topic>`. Do not push to another agent's branch.
- Fetch before starting and before each push: `git fetch origin development` and rebase or merge it.
- Keep commits small and single-purpose, and run `python3 tools/verify_migration.py` before pushing.

## File ownership during the modular refactor
While `feature/modular-core` is open, these files are being split into services. Other agents should not edit them; ask the owner or wait for the merge.

| File | Owner branch |
|---|---|
| `godot/server/auth_http.gd` | `feature/modular-core` |
| `godot/next/scripts/bootstrap.gd` | `feature/modular-core` |
| `godot/next/scripts/module_manager.gd` | `feature/modular-core` |
| `godot/shared/modkit/**` | `feature/modular-core` |

New features should be written as modules (see `MODULE-ARCHITECTURE.md`) and do not need those files.

## Handing work over
Leave the branch pushed, describe state in the PR, and note anything unfinished in `godot/server/AUTH_STATUS.md` or the PR text. Never commit credentials, keystores, saves or caches.
