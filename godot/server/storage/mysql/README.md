# MySQL account storage — 0.1.0

This optional server storage adapter implements `load_accounts()` and
`save_accounts(accounts)` for the Godot authentication service. Windows and Android
clients call the Godot server API; they receive no database credentials. JSON
remains available for isolated development with `AUTH_STORAGE=json`. Selecting
`mysql` fails closed if the database, schema, client tool, or credentials fail.

## Deployment configuration

The server image installs the MariaDB command-line client, which speaks MySQL's
protocol. The application remains Godot. The adapter currently executes blocking
client queries; this is suitable for development, not a high-concurrency release.
Paths passed to `MYSQL_DEFAULTS_FILE` and the query directory must be absolute
Linux paths. The query directory must contain no spaces or shell metacharacters.
Credentials and queries are never passed as command-line SQL/password arguments.

Prepare three private files outside the checkout:

- `mysql-password`: random application database password.
- `mysql-root-password`: a different random database administration password.
- `mysql-client.cnf`: the client options below, with the application password.

```
[client]
host=mysql
protocol=TCP
user=ironclad
password=YOUR_APPLICATION_DATABASE_PASSWORD
database=ironclad
```

Give the files restrictive permissions and allow UID 10001 in the server container
to read the client options file. Set `MYSQL_CLIENT_CONFIG_FILE`,
`MYSQL_PASSWORD_FILE`, and `MYSQL_ROOT_PASSWORD_FILE` to those host file paths.
For remote database connections configure the client's CA/certificate validation
options; the example above is for the private Compose network. This does not
provide TLS for the client-to-Godot HTTP API.

Validate configuration before deployment:

```
docker compose -f compose.yaml -f compose.mysql.yaml config -q
sh build-server.sh
```

Start the stack only in an approved environment:

```
docker compose -f compose.yaml -f compose.mysql.yaml up -d --no-build
```

MySQL has a persistent named volume and no published database port. Version 001
runs on a new database volume. On an existing volume apply the SQL migration with
an administrative database account before starting the application. Never remove
the database volume to upgrade a schema. This deployment configuration was
validated; the container image was not built during this change because workspace
storage is constrained. Integration tests used MySQL Community Server 8.0.44.

## Importing existing server accounts

Back up `/data/accounts.json` first. For a new empty MySQL schema only, enable
`AUTH_IMPORT_JSON=1` on one controlled startup with the same `/data` volume.
Import is transactional and preserves the source file. An existing database is
never replaced from the legacy file. If a legacy file exists and import was not
explicitly enabled, startup fails rather than silently presenting an empty account
list. Disable the import setting after verifying the import. Accounts that lived
only on an old phone client are not imported by this server-file migration.

The adapter preserves the full legacy account document, including existing
characters, friends and profiles. Each account is a separate database row with
unique username and public ID indexes. Writes currently replace the account
snapshot in a transaction. A locked revision counter prevents a stale server
instance overwriting newer data. This is a compatibility implementation; incremental
account/session repositories are required for production scale.

## Backup and recovery

Use `mysqldump --single-transaction --routines --no-tablespaces` with a private
client options file and an appropriate backup account. Store dumps securely: they
contain account data and password/token hashes. Restore into an isolated database,
including the stored procedure, and verify before directing the server to it.
The integration suite tests a real dump and restore. Backups are not automatically
scheduled by this module.

## Tests

With MySQL 8+ binaries and their shared libraries installed:

```
MYSQL_BIN_DIR=/absolute/path/to/mysql/bin python godot/server/tests/run_mysql_integration.py
python godot/tests/image_retention_test.py
```

The runner creates a separate, socket-only database under ignored `work/`. It
stops its own processes and retains test files for inspection. It never contacts
the configured production database. `MYSQL_TEST_DIRECTORY` may reuse only a
disposable directory created by this runner: the test database is reset.

Tested: writes, SQL-like/Unicode content, database uniqueness, stale writer
rejection, transaction rollback, process restart, dump/restore, explicit legacy
import, preserved source file, no reimport overwrite, outage rejection, and actual
Godot HTTP account/session/profile behavior across an application restart. Core
storage loading was also tested with the adapter physically removed; selecting a
missing adapter fails instead of falling back to empty storage.

## Optional module documents

Migration `002_module_documents.sql` adds the generic namespaced document table.
Apply it to an existing database before enabling Activity Center or Profile Avatar
providers. Those modules use the core `module_document_store.gd` contract; they do
not read each other's tables or access client credentials. Writes use optimistic
document revisions. Real MySQL tests cover stale-write rejection and HTTP activity/
portrait persistence across a Godot restart with no JSON fallback.
