# Community events (client) 1.1.0

The **Events** page of the community (UI slot `page.events`) and, from 1.1.0, the
**UPCOMING EVENTS** panel on Home (`hub.rail.events`): the next three events you may see, with
their local time and how many are going; tapping one opens Events. Reads `/v1/events/` from the
server's `events` module. Switched off, the Events button shows a short notice and the panel is gone.
Tests: `tests/module_pages_test.gd`, `tests/hub_rail_test.gd`.
