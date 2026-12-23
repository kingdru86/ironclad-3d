# Combat: Roaming (server) 0.1.0

Monsters with nobody to chase wander around home instead of standing still: pick a spot within
the roam distance, walk there at `walk_share` (35%) of their speed, rest 2–6 s (`pause_seconds`),
repeat. A spawn group's `"roam"` (metres) sets its monsters' distance; `0` keeps them still;
otherwise `roam_m` (14). Spots stay outside the town and inside 80% of the leash, so wandering
never makes a monster give up a chase. Uses the combat hook `combat_mob_idle`. Stores nothing.

Wandering is in straight lines over open ground: the server has no map of walls or trees yet.
Switched off, monsters stand at home until someone comes near.
Tests: `tests/town_test.gd`.
