# Parties (client) 0.1.0

Client side of `godot/server/modules/party`. While signed in it asks for your party every 15
seconds; the server decides everything.

UI slots it fills:
- `friend.action.party` ({username} → `[[label, Callable]]`): **INVITE TO PARTY** for a friend
  not in your party, **JOIN PARTY** when their open party has room. The community's friend rows
  show these in their menu.
- `hub.rail.party`: the PARTY panel on the community Home: members (♛ leader) with character and
  world, ✕ to remove (leader), LEAVE, "Open to friends" (leader), invites with ✓ / ✕.
- `hud.party`: the in-game party list under MENU (characters and classes, or "Solo expedition").

Switched off, friend rows have no party actions and the HUD shows "Solo expedition".
Tests: `tests/party_client_test.gd`.
