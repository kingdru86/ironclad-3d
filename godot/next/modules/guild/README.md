# Guilds client (`guild` 0.1.0)

The Guild panel, opened from **SOCIAL > GUILD** (the core's `hud.social.guild` slot).

- Without a guild: your invites (ACCEPT / DECLINE) and a form to found one.
- In a guild: name, version and size, the notice (leaders and officers edit it), the roster with
  who is online, and the buttons your rank allows: PROMOTE / DEMOTE / LEADER / REMOVE, INVITE,
  LEAVE and DISBAND. The server decides every action; refusals show under the panel.

Talks to the server's `guild` channel and passes messages on through the event bus
(`guild.message`, `guild.send`). Parts add tabs through `guild.tab.<id>` slots.

| Part | What it adds |
|---|---|
| [`guild-chat`](chat/) | the CHAT tab; lines also go to the HUD chat as `[Guild]` |

Switched off, SOCIAL has no GUILD entry and nothing else changes. Test: `tests/guild_client_test.gd`.
