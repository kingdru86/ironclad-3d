# Realistic Time (server module)

Plug-in shared time of day for the whole server. Drop this folder in, list it in `modules/catalog.json`, and `/v1/world/clock` appears; remove it (or switch it off in the staff console) and it disappears without touching any data, because the clock stores nothing.

Config: `mode` (`accelerated` or `real_time`), `cycle_minutes` (accelerated), `daylight_percent`, `utc_offset_hours` (real_time), `epoch_unix`. See `docs/REALISTIC-TIME.md`.
