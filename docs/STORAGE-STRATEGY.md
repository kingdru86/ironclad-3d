# Storage strategy: from snapshots to record-level persistence

Status: the plan below is **not implemented**. Only the file backend's safety work (next section) is done. The record-level MySQL backend waits for review of this document and for a MariaDB server to test against.

## Done: file backend safety (`godot/server/json_file.gd`)
- Every save of `accounts.json` and of module documents writes `<file>.tmp`, keeps the previous readable file as `<file>.bak`, then renames over the real file. A failed write leaves the old file in place.
- A damaged `accounts.json` stops the server from starting (fails closed). The operator can restore the previous save by starting with `AUTH_RECOVER_FROM_BACKUP=1`. It is opt-in because the backup is one save older and could bring back a session revoked in that last save.
- Module documents (messages, posts and so on) fall back to their backup automatically.
- Tests: `godot/server/tests/json_file_test.gd`, `tools/test_storage_recovery_http.py`.
- Not solved by this: write amplification (the whole account file is still rewritten on each change) and everything about the MySQL backend.

## Today
- Default backend: one JSON file (`accounts.json`) per server, rewritten as a whole for each change.
- MySQL backend (`server/storage/mysql/repository.gd`): the whole account set is one JSON snapshot guarded by a revision number (`ironclad_auth_state`, `ironclad_auth_accounts`; `CALL ironclad_auth_save(revision, hex)`), reached through the `mariadb` command-line client.
- Modules get `ModuleDocumentStore`: one JSON document per name under the module's namespace.

## Problems
1. **Write amplification.** Any login, session or friend change rewrites every account. Cost grows with the player count.
2. **Lost updates.** The revision check rejects a concurrent save but the whole request is retried; two busy servers would thrash.
3. **No partial recovery.** A corrupt snapshot affects everyone; there is no per-record history.
4. **Process spawn per call.** The CLI client is slow and cannot pool connections or use prepared statements.
5. **Modules are second-class.** Their documents live outside any transaction with the account change that triggered them.

## Target
Record-level tables, written inside transactions:

| Table | Key | Notes |
|---|---|---|
| `accounts` | `user_id` | username (unique, lowercase), password hash params, level, privacy, profile fields |
| `sessions` | `token_hash` | `user_id`, created, last_seen, device label, expiry |
| `recovery_codes` | `(user_id, code_hash)` | `used_at` |
| `friendships` | `(user_a, user_b)` | status (`pending`/`accepted`/`blocked`), direction |
| `permission_overrides` | `(user_id, permission)` | grant or deny |
| `module_state` / `module_records` | `(module_id, record_key)` | per-module JSON documents, same transaction scope |
| `schema_migrations` | `(scope, step_id)` | core and per-module steps, applied once |

Rules: parameterised statements only; one transaction per request; optimistic `version` column on mutable rows; secrets only as hashes.

## Migration strategy (no downtime for data, reversible at each step)
1. **Introduce a repository interface** (`accounts`, `sessions`, `friendships`, ...) in the new `account_store` service. The current snapshot code becomes its first implementation, so behaviour does not change and tests stay green.
2. **Add the record-level MySQL implementation** behind the same interface, with a native client (or a pooled connector) instead of the CLI. Cover it with the same contract tests as the JSON backend.
3. **Import tool** (`tools/migrate_storage.py`): reads the snapshot, writes records in one transaction, verifies counts and a per-account checksum, and refuses to run twice. The snapshot is left untouched as the rollback copy.
4. **Dual-read period**: the server starts against the new backend; if verification fails, set `AUTH_STORAGE=json|mysql-snapshot` to return to the old one. Nothing is deleted.
5. **Retire the snapshot** only after an agreed soak period and an explicit operator decision.

## Module data
- A module's persistence is namespaced by its manifest `migration_namespace`.
- Disabling or removing a module never deletes its records. A separate, explicit `--purge-data` action does, and it is audited.
- Reinstalling resumes from `module_state` (applied steps), so migrations never replay.
- Until the relational backend lands, module documents keep using `ModuleDocumentStore`; the module API (`read_document`/`write_document`) stays the same so modules need no change.

## Open decisions for the owner (proposed defaults in brackets)
- Hosted MariaDB/MySQL only, or also SQLite for single-server installs? [MariaDB/MySQL only: Godot has no built-in SQLite and the JSON backend already covers a single small server.]
- Acceptable maintenance window for the import step. [A few minutes with the server stopped.]
