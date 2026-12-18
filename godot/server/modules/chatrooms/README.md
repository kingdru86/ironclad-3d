# Chat rooms family (server)

Public chat rooms are one parent module and two parts. Each part is its own module with its
own switch, lists `chatrooms` under `requires` and lives in a sub-folder here. Every route path,
the saved `rooms` document and the config keys (`max_message_chars`, `history`,
`member_ttl_seconds`, still set on `chatrooms`) are unchanged.

| Module | Folder | What it does | Switched off |
|---|---|---|---|
| `chatrooms` (parent) | `./` | The four official rooms and player rooms: `GET /v1/rooms/list`, `GET /v1/rooms/messages`, `POST /v1/rooms/create`, `/join`, `/leave`, `/say`; members, blocks, text rules and limits | No chat rooms |
| `chatrooms-moderation` | `moderation/` | `POST /v1/rooms/topic`, `/kick` (with the 10-minute rejoin ban), `/close`, `/delete_message` | Those routes answer 404 and nobody is kept out |
| `chatrooms-history` | `history/` | Each room keeps the configured `history` lines and a newcomer sees what was said before they joined | A room keeps a 100-line live buffer and a player sees only what is said after they join |

The parent offers the service `chatrooms.rooms` (itself). A part finds it when it starts and calls
`register_part(id, self)`; the hooks are listed at the top of `server.gd`. Parts never call each other.

Tests: `tests/chatrooms_test.gd` (behaviour through the module host; the same file passes on the
code before the split) and `tests/chatrooms_family_test.gd` (parent alone, each part alone, a part
without its parent, and the host's start and stop order). `tools/test_chatrooms_http.py` covers the
live server.
