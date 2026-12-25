# Staff Console

The staff page (`page.staff`, opened from Settings). It only shows what the server's staff routes
return and sends the change a staff member asks for; the server checks every permission and
writes each change to the audit log.

| Tab | Route | Who |
| --- | --- | --- |
| Accounts | `/v1/admin/accounts`, `/account/level`, `/account/permissions` | Staff can read; Administrators change levels and permissions |
| Audit | `/v1/admin/audit` | Moderator and up |
| Reports | `/v1/messages/reports`, `/v1/activity/reports` | Moderator and up |
| Modules | `/v1/admin/modules` | Administrators |
| Items | `/v1/admin/items/give` | Administrators (`items.manage`) |

**Items** gives one weapon or off-hand of any kind, level (1–140) and rarity to a player (leave the
name blank for yourself). It lands in their bag at once if they are in the world with room;
otherwise it waits (up to 20) and arrives the next time they enter the world. Gifts are unbound to
any class and audited as `items.give`. In Single Player this page is the ADMIN PANEL.

Removing the module removes the page; the server routes stay and keep refusing non-staff.
