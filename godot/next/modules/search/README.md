# Community search (client) 0.1.0

The **SEARCH** page (UI slot `page.search`), opened from the ⌕ button in the community's top bar.
One box finds players (exact name or 7-digit User ID), guilds, groups and events, grouped by kind.
A player opens their profile, a group or event opens its page, a guild shows its members and
world. Reads `GET /v1/search/find?q=` from `godot/server/modules/search`. Switched off, ⌕ shows a
short notice. Tests: `tests/hub_header_test.gd`.
