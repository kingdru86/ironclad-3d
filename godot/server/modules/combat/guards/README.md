# Combat: Town Guards (server) 0.1.0

Hired guards keep the peace inside the city walls (the combat safe zone, now the whole walled
city: `safe_half_extent` 138 m around the centre). No fighting there: no player against monster,
no player against player, and no attacking anything standing in town.

- 10 guards stand at the four gates and in the square (`posts`). They are **City Guard, level
  140**, built as strong as a level-140 can be (`guard`: about 140,000 life and 3,900–4,700 damage a
  hit after level-140 scaling, 9,000 armour, 6,000 resistance, one swing a second, 25% crit and
  dodge). They give no XP or loot, and come back 60 s after falling.
- A player whose attack is refused for being in town is warned once (`warnings`); trying again
  makes them an **outlaw** for 60 s (`outlaw_seconds`). Guards hunt outlaws inside the walls and
  up to 10 m outside (`watch_m`) until the time is up or the outlaw dies.
- Monsters inside the walls or within 10 m of them are cut down on sight. (Monsters are also
  turned back by combat itself before they enter.)
- Each guard deals with offenders within 90 m of its post (`sight_m`), nearest first, and walks
  back to its post afterwards.

Clients get `{"op": "warning", "text"}`. Stores nothing (marks last until a restart). Uses the
combat hooks `combat_mob_step`, `combat_attack_refused` and `combat_player_killed`, and the
parent's `add_mob`, `remove_mobs`, `hit_player` and `mob_hits_mob`. Switched off: no guards;
fighting in town is still refused.
Tests: `tests/town_test.gd`.

Aiming at a guard is never an offence (the client will not target them, and a tap on one only
says so). Presses within 2 seconds count as one try, and two warnings come before outlawry.
