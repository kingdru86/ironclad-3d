# Friend presence (client) 1.1.0

While signed in it sends your status every 45 seconds and asks which friends are on. Friends in
the world show as **In game • Character (World)** when they let friends see it.

UI slot `social.presence_picker`: the status picker under your name on the community Home
(● Online, Away, Busy or Invisible). The choice is kept on this device (`user://presence.cfg`).
Needs the server's `presence` 1.1.0 (for Busy). Switched off, friends show as offline.
Tests: `tests/hub_rail_test.gd`.

1.2.0: UI slot `account.status` → {states, current, set} for the community's account menu.
