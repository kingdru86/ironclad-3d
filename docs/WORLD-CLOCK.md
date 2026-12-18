# World clock and day/night cycle

One shared clock for the whole server, owned by the server module `world-clock`; the client module `sky` only reads it and sets the lighting. Every player sees the same sky.

- **Length:** one in-game day (24 in-game hours) is `cycle_minutes` of real time, default **500 (8 h 20 min)**, half daylight (`daylight_percent` 50: sun up 06:00 to 18:00 in-game, dawn the hour before and dusk the hour after). One in-game hour is about 20.8 real minutes.
- **Why 8 h 20 min and not 8 h:** 8 hours divides a real day exactly, so the same real time would always show the same sky. 500 minutes shifts the sky about an hour earlier each real day, so a player who logs in at the same time every day sees dawn, day, dusk and night in turn. Simulated for a 2-hour session starting at 08:00, 12:00 or 19:00, a night or twilight appears on most days of a fortnight and never more than two day-only days in a row. Change the length in the module's config (60 to 2,880 minutes).
- **No drift, survives restarts:** the clock stores nothing. The hour is computed from real time and a fixed `epoch_unix` (the moment it was midnight in the game), so a restart changes nothing.
- **Route:** `GET /v1/world/clock` (signed in, 120 per minute) returns `hour`, `day`, `period`, `next_period`, `seconds_to_next`, `cycle_seconds`, `sunrise`, `sunset` and `server_time`. Other server modules (shops, spawns, events) can build on `state_at()` so time-of-day rules always match the sky.
- **Client:** asks every 5 minutes, keeps time between answers, updates the sky 4 times a second. Lights in the group `graphics_sun` are the sun and environments in `sky_environment` the sky. With the module off, or no server clock, lighting is unchanged.
- **Not built yet:** an in-game clock display, time-of-day rules for spawns and shops, and a moon with phases.
