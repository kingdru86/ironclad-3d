# combat-hud (client) 0.1.0

Draws what the server's combat snapshot says beyond life: Energy, Barrier and Fortify bars,
status icons (own and target's), skill and passive icons with cooldowns, and a target frame
coloured by tier with a portrait for the three bosses. Art lives in `art/` (see
`art/README.txt` for sizes and the bar clipping rules). Icon file names are the server ids.

- Needs the `combat` client module, which publishes the event-bus topic `combat.snapshot`
  (`{"me": snapshot me, "target": snapshot row of the target}`). With either off, nothing is drawn.
- Display only; the server stays in charge. A missing picture is replaced by a short text label.
- `hud_model.gd` holds the pure rules (art paths, bar mask, icon lists); `provider.gd` builds the nodes.
- Positions are constants at the top of `provider.gd`; they have not been checked on a real
  screen yet.
- Test: `godot/next/tests/combat_hud_test.gd`.
