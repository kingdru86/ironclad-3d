# Guilds (`guild` 0.1.0)

A parent module. **Characters** join guilds, and each guild belongs to one game version
(an Eternal guild holds only Eternal characters, a Seasonal guild only Seasonal ones).

- Ranks: one leader, officers, members.
- Anyone without a guild founds one; names are 3–20 letters, digits and spaces, unique.
- Leader and officers invite characters online in the same version. Invites wait up to 7 days
  and also arrive as a notification.
- Officers remove members. The leader removes anyone, promotes and demotes, hands the guild on,
  writes the notice (120 characters) and disbands it. The last member leaving disbands it.
- At most `max_members` (default 50) per guild, 500 guilds, 10 waiting invites per character.

Realtime channel `guild`; the ops are listed at the top of `server.gd`. Service `guild.core`:
`guild_of`, `online_members`, `member`, `send_to`, `deny`, `add_part`, `remove_part`.
All guilds are one document (`guilds`), so removing the module leaves core data untouched.

| Part | What it adds |
|---|---|
| [`guild-chat`](chat/) | guild chat: a member's line goes to every member online (nothing stored) |

Guild milestones (0.5.0) carry the guild's name (`guild`) so feed cards can show it.

Tests: `tests/guild_test.gd`.
