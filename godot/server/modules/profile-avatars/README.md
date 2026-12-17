# Profile Avatar server provider 1.0.0

GET `/v1/avatars/profile?username=...` returns public portrait metadata to an
authenticated caller. POST `/v1/avatars/select` changes only the current account's
known portrait ID. `neutral-wanderer` is the universal default; the free catalog also
contains `male-wanderer`, `female-ranger`, `female-mage`, `female-guardian`.

Owned document: namespace `profile-avatars`, key `avatars`, mapping account names
to approved IDs. Persistence uses the core namespaced store and MySQL migration 002
when MySQL is configured. JSON development mode remains testable. No client paths
or arbitrary image bytes can be stored as portrait IDs. Disable preserves choices.
Tests verify ownership, bad-ID rejection, restart and optional-module persistence.
