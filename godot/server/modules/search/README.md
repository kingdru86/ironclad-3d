# Community search (server) 0.1.0

One search box for the community: `GET /v1/search/find?q=` (2–40 characters, 20 a minute).

- **Players**: an exact username or 7-digit User ID only, so names cannot be browsed; left out
  when blocked either way or when their profile is hidden from you.
- **Guilds, groups, events**: found by the modules that own them. This publishes the event
  `search.query` {query (lower case), viewer, friends, permissions, add}; a module calls
  `add.call({kind, id, title, subtitle})` for each row the viewer may see. `guild` (name contains), `groups`
  (not invite-only unless you are in or invited) and `events` (public, or your friends') do so.
- Rows are cleaned here (known kinds, plain text, 60/80 characters) and capped at 8 a kind and 30
  in all. Stores nothing. Without the module the community's search shows a short notice.
Tests: `tests/search_test.gd`.
