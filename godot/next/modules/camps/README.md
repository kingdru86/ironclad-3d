# Camps (client) — 0.1.0

Draws the bandit camps out in the wilds. Pairs with the server part `combat-camps`
(`godot/server/modules/combat/camps`), which owns the bandits, the raids and where the camps are.

## What it does
- Listens to `combat.ready` (the combat module republishes the server's "ready" message) and reads
  its `camps` list: `[{"id", "name", "p": [x, z]}]`.
- Each camp gets two tents, a campfire with flames and a warm light, supply crates, a banner
  tinted in the camp's own colour, a 13 m ring of palisade sections with a gap facing town, and a
  spiked barricade either side of the gap. Drawn out to 220 m (the light fades out by 120 m).
- Scenery only: no collisions and no rules.

## Art
`props/<name>.glb`: tent, campfire, crates, banner, palisade, spike_barricade (see
`props/README.md`). A missing file is skipped. The banner cloth's `#FEC639` is repainted per camp.

## Contracts
- Event in: `combat.ready` (from the client `combat` module).
- Dependencies: `core-world`, `combat`. Without the server part no camps are listed and nothing is
  drawn.

## Switching off
Removes every camp. Nothing is stored.

## Tests
`tests/camps_client_test.gd`.

Camp meshes use Ember lighting with banner tints intact. The animated flame remains unshaded.
