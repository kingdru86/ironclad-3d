# Realistic Time: world clock and day/night cycle

A plug-in module pair. The server module `realistic-time` owns one shared clock for the whole server; the client module `realistic-time` only reads it and sets the lighting. Both are optional: without them the game runs with fixed lighting, and nothing is stored, so removing or switching them off loses no data.

**Two modes** (server config `mode`): `accelerated` (default, the 8 h 20 min day below) and `real_time` (the in-game time is the real 24-hour clock, shifted by `utc_offset_hours`, for a plain 24-hour time system). Every player sees the same sky.

- **Length:** one in-game day (24 in-game hours) is `cycle_minutes` of real time, default **500 (8 h 20 min)**, half daylight (`daylight_percent` 50: sun up 06:00 to 18:00 in-game, dawn the hour before and dusk the hour after). One in-game hour is about 20.8 real minutes.
- **Why 8 h 20 min and not 8 h:** 8 hours divides a real day exactly, so the same real time would always show the same sky. 500 minutes shifts the sky about an hour earlier each real day, so a player who logs in at the same time every day sees dawn, day, dusk and night in turn. Simulated for a 2-hour session starting at 08:00, 12:00 or 19:00, a night or twilight appears on most days of a fortnight and never more than two day-only days in a row. Change the length in the module's config (60 to 2,880 minutes).
- **No drift, survives restarts:** the clock stores nothing. The hour is computed from real time and a fixed `epoch_unix` (the moment it was midnight in the game), so a restart changes nothing.
- **Route:** `GET /v1/world/clock` (signed in, 120 per minute) returns `hour`, `day`, `period`, `next_period`, `seconds_to_next`, `cycle_seconds`, `sunrise`, `sunset` and `server_time`. Other server modules (shops, spawns, events) can build on `state_at()` so time-of-day rules always match the sky.
- **Client:** asks every 5 minutes, keeps time between answers, updates the sky 4 times a second. Lights in the group `graphics_sun` are the sun and environments in `sky_environment` the sky. With the module off, or no server clock, lighting is unchanged.
- **Eight phases** (owner design): the daylight hours are split into four equal phases, `morning`, `mid_morning`, `afternoon`, `late_afternoon`, and the night into four, `evening`, `late_evening`, `midnight`, `pre_dawn`. With the defaults each lasts about 62.5 real minutes (3 in-game hours), and the sky blends smoothly between them. The route also returns `phase`, `phase_index`, `phase_progress`, `seconds_to_next_phase` and `is_night`. In-game, the sun's height and the shadows follow the hour, so the four daylight phases give four different sun positions.

## How other modules should use it (design, not yet built)
These fit `docs/MASTER-DEVELOPMENT.md` (Battle Pets as an independent capture/collection/trade module, enemies as reusable definitions with respawn and loot, trading with duplication protection, Conquer-style HUD clock) and the ten realms in `docs/design-reference/ELEMENTAL-PANTHEON-DESIGN.md`.
- **Phase tags:** a creature or enemy definition, a spawn table entry and a loot table entry may carry `phases`: a list of phase names, `"day"`, `"night"` or `"any"`. The spawner and loot roller ask `state_at()`; nothing is stored on the clock.
- **Stamp at creation:** when a night-only creature is caught or an item drops, record the phase (and world day) on the new record from the server's own clock. Trades and the market then read that stamp and cannot be forged by the client.
- **Day and night variants of a weapon:** the item stores the phase it dropped in and the variant follows from it (for example a Fire-realm form from daylight and an Ice-realm form from night, matching the ten realms in the pantheon design). Any further form is a separate upgrade.
- **Battle Pets must stay optional:** the pet module reads the clock only through the route or `state_at()`, never edits it, and works with the clock module off (everything counts as "any").
- **HUD:** the Conquer-style clock (top right) should show the in-game time and phase from the client `realistic-time` module's `current_hour()`.
- **Weather, wind and tides** (water rougher at night) later read the same phase; they need their own modules.
- **Seasonal and Blitz are separate:** those are 8-month and 5-month world rounds. The day cycle has no calendar year yet. If one is added (a 365-day in-game year is 365 x 8 h 20 min of real time, about 127 real days) it should be its own module reading the same clock.
- **Not built yet:** an in-game clock display, time-of-day rules for spawns and shops, and a moon with phases.


## Part of Realistic Adaptations

Realistic Time is a sub-module of **Realistic Adaptations** (module id `realism`, server and client). The parent holds
the settings every realism feature shares (`strength`, 0 to 100, served at `GET /v1/realism/status`) and a hub on the
client where running features register themselves. Realistic Time lists `realism` under `requires`, so:

- the parent loads first, and a sub-module is not started without it;
- the parent cannot be switched off while a sub-module is running, so nothing is left half working;
- remove the parent and every realism sub-module stays off, but the rest of the game runs as before.

Future realism features (weather, water, nature, animals, pathing) follow the same pattern: their own module folder,
`requires: {"realism": "^1.0.0"}`, and `register(id, label)` on the hub in `module_enable`.

## Realistic Spawns (day and night creatures)

`realistic-spawns` is a second sub-module of Realism. It reads the clock through the `realism.clock` service that
Realistic Time provides and answers `GET /v1/spawns/active` with the creature kinds that are out in the current phase.
Rules are a list of `kind:when` entries in its config (`any`, `day`, `night`, or phases joined with `+`). The defaults use
the kind ids of the combat module: the Zombie walker is out always; birds, small infected and Carrion by day;
stalkers, brutes, Scrap Raiders and Rust Hounds at night (the raiders and hounds share the rusted look). Change them with `MODULE_CONFIG`.

A kind with no rule is always out. With Realistic Time off there is no clock, so nothing is hidden. The combat module is
not edited: when its owner wants phase-based spawns, its respawn step asks the `realistic-spawns` service or route first
(that step is separate work on the combat branch, which this stack does not touch).
