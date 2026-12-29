# Ember foliage

One shared 4 × 4 sheet for trees, bushes, climbing vines and leaf details. The assets are generated from the supplied visual references and packed for review outside the game.

| Row from top | Left to right |
| --- | --- |
| 1 | Lime, emerald, sage and olive canopy clusters |
| 2 | Left branch, upright branch, low fan, right branch |
| 3 | Short ivy, long ivy, curling vine, broad ivy |
| 4 | Single leaf, three-leaf cluster, willow spray, oak sprig |

Use nature_atlas.png as 2048 × 2048 sRGB with straight alpha. Each 512 × 512 cell includes at least 16 pixels of transparent padding per edge. For zero-based column and row, use (local UV + vec2(column, row)) / 4. Enable mipmaps, alpha edge repair, two-sided rendering and alpha scissor around 0.45.

Use nature_normal.png as 1024 × 1024 linear tangent-space OpenGL (+Y) with identical UVs. Relief is estimated from painted detail. Start at 0.6 normal strength.

The Godot preview uses a temporary cutout material with Ember lighting and selected cells. Scenery textures by FreeStylized.com. The preview is for review only.
