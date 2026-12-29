# World map (`world-map` 0.1.0)

Fills **Sharktooth Island** around Foundry City. The island is 7 x 7 maps of 500 m (3.5 km
across); this module streams the 3 x 3 maps around the player, building one per frame, and frees
the rest. Each map has ground, collision, trees and the sea around the island, and the walkable
area becomes the whole island.

| Maps | Land |
|---|---|
| Foundry City and the mill farmland | built by Foundry West (`built_maps()`); left alone here |
| the other 7 maps around Foundry (ring 1) | a fixed layout, standing in for hand-built maps to come |
| the outer 40 (rings 2 and 3) | generated from the season's seed sent by the server, so the same for everyone and new each season |

`land.gd` makes the land from a seed, the same on every device: each map's region from the
sector index sets its ground (flat farmland, wooded forests, desert dunes, frostpeak and volcanic
mountains, ocean maps under the sea), blended between maps so regions fade into each other; the
island sinks into the sea at its rim and settles to Foundry's level next to built maps.

A label left of the minimap names the region and its danger, rising from Foundry: **Safe**,
**Outskirts**, **Wilds**, **Deep wilds** (the server's world-map module decides gameplay with it).
Switched off, the island and the label are removed and the old walkable area returns.
Tests: `tests/world_map_client_test.gd`.

The island, distant trees and sea use Ember lighting.
