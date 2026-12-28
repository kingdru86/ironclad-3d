# Combat: Camps (`combat-camps` 0.1.0)

Bandit camps out in the wilds, and the raids they send against Foundry City.

## Camps
Three camps (setting `camps`): Crow's Rest (north-east), Rotten Mill (south-west) and Blackfang
Hollow (west), 240–305 m from town. Each has a Bandit Chief (elite) and five Bandits around it.
At camp they behave like any monster: they guard it, roam it (8 m) and chase whoever comes near.
The danger part scales them by distance, so camp bandits are about level 12–14. Fallen bandits
come back at their camp (90 s; the chief 5 minutes).

## Raids
Every 20–35 minutes (`raid_every_minutes`) a random camp with enough bandits at home sends
three of them (`raid_party`) to the nearest town gate (`gates`, just outside the north and south
gates). Everyone in the world sees: *"Bandits from Crow's Rest are raiding Foundry City from the
north!"* On the way they fight any player outside town or town guard within 8 m (`fight_m`);
they never step inside the walls, and they leave wild monsters alone.

A raid ends, and everyone hears how, when:
- every raider has fallen: **driven off** (the guards usually see to that at the walls);
- the raiders hold the gate for 60 seconds (`siege_seconds`): they **loot** 40–120 gold
  (`loot_gold`) from the city treasury (never more than it holds) and go home;
- 6 minutes pass (`raid_give_up_minutes`): they **give up** and go home.

Only one raid at a time. Killing raiders gives XP and loot like any monster.

Uses the combat hooks `combat_tick`, `combat_mob_step`, `combat_monster_killed` and
`combat_ready_fields` (the camps' ids, names and places go to each player with "ready", for the
client's `camps` module to draw), the
`economy.core` treasury when it runs (without it a held gate loots nothing), and the client's
`warning` notice. Stores nothing: after a restart the first raid comes after a full wait. Switched
off, the camps and their bandits are gone. On the client, bandits stand on a character body
dressed by the appearance module. Tests: `tests/camps_test.gd`.
