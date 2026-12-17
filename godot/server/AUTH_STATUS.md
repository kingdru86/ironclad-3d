# Priority 1: authentication and account persistence

Status: INCOMPLETE. This service is a development implementation, not an
internet-ready authentication deployment.

Implemented security foundation:

- PBKDF2-HMAC-SHA256 with 600,000 iterations and 128-bit random salts;
  successful legacy sign-in upgrades old SHA256 credentials.
- Cryptographic 256-bit bearer tokens; only token hashes stored by the server.
- Expiry and logout revocation persist across storage reloads. Predictable tokens
  from older builds require sign-in again; account records are preserved.
- Registration always assigns Player. OWNER_USERNAME no longer grants privileges
  to anyone who happens to register the configured name.
- Bounded connections/request sizes, malformed JSON/length rejection, and login
  attempt throttling. Password derivation currently blocks the Godot main loop;
  worker scheduling remains required before concurrent/public deployment.
- Client request queue preserves consecutive profile/friends/character requests;
  unauthorized responses clear the local session and expose server errors.
- Corrupt account files prevent startup instead of silently resetting accounts.
- MySQL storage adapter with normalized account rows, database uniqueness,
  transactional snapshot writes and optimistic revision checks. An explicit import
  preserves the server's legacy JSON file. Database failure rejects API requests
  instead of creating local accounts or silently selecting another backend.

MySQL integration tests ran against Community Server 8.0.44: transactions, unique
IDs, stale writers, rollback, restart, dump/restore, import, outage, and actual HTTP
registration/profile/session/logout across a Godot server restart. See
`storage/mysql/README.md` for setup and the repeatable test runner.

Executed regression suite:

```
AUTH_TEST_DIR=/absolute/path/to/empty/test-directory godot --headless \
  --path godot/server --script tests/auth_test.gd
```

Uses isolated storage. Verifies the KDF against Python hashlib, credential rejection,
registration, privilege injection rejection, token hashing, empty/expired/revoked
session denial, repository reloads, duplicate accounts, throttle, and corrupt data.

Remaining acceptance gates before Priority 1 is complete:

- Production database scaling: replace snapshot transactions and blocking CLI
  execution with incremental asynchronous operations. The optional MySQL Compose
  configuration is validated but its image build/deployment still needs testing.
  Storage is MySQL only when explicitly configured; JSON is the development default.
- TLS transport and certificate verification for actual phone/PC connections.
  Current HTTP must remain on a trusted isolated development network.
- Move expensive password verification off the game loop and add bounded global,
  connection/IP and registration abuse controls.
- Multiple device sessions, password changes, account recovery, secure device token
  storage/biometric binding, configurable remember-device semantics.
- Full client flow wiring, removal of local-auth bypasses, remote endpoint settings,
  Windows/Android integration and restart/reconnect testing.
- Validate optional-module independence and persistence write failures.

Do not describe this priority as complete based on parsing or these tests alone.
