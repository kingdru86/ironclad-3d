# Achievements and titles (`identity-achievements` 0.1.0)

A part of [`identity`](../). Awards badges from `activity.milestone` events that the game's modules
publish ({user, milestone, value}): levels 10 / 50 / 100 / 140, rebirths 1 and 3, founding and
joining a guild, and (0.2.0) a Legendary find and a Mythic find (title: the Fortunate). Each badge is awarded once. Some unlock a title (the Initiate, the Veteran, the
Champion, the Ironclad, the Reborn, the Thrice Reborn, Founder) that the player may wear with
`POST /v1/identity/title {title: id or ""}`; unearned titles are refused. No route awards anything.
Switched off, identity shows no badges or title and the title route is gone; earned badges are kept.
