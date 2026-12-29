# Ironclad texture library

Hand-painted, seamless PBR textures from **FreeStylized.com** (see `LICENSE-FreeStylized.txt`):
free for commercial and non-commercial use. Credit "Textures: FreeStylized.com" wherever the
game lists its credits. `index.jpg` shows every set at a glance.

This folder is source art, outside the game project (`godot/next`), so nothing here is shipped
until a module copies what it uses into its own folder at the game's sizes.

## Files in each set

| File | Size | What it holds |
|---|---|---|
| `<set>_color.jpg` | 2048 | base colour (sRGB), JPEG quality 95 |
| `<set>_normal.png` | 1024 | normal map, **OpenGL** (+Y up), which is what Godot uses |
| `<set>_orh.png` | 1024 | packed, linear: **R** = ambient occlusion, **G** = roughness, **B** = height |

Metallic maps were all black (none of these are metal) and are left out; the DirectX normal maps
are left out because Godot uses the OpenGL ones.

## Sets

- **Bark** `bark_01`–`bark_11`: tree trunks, fence stakes, posts, wooden props
  (`bark_10` is birch; `bark_04` and `bark_08` are mossy).
- **Grass and ground** `grass_01`–`grass_10`, `grass_with_rocks_01`, `moss_ground_01`–`03`,
  `ground_with_roots_01` (forest floor). `grass_09` is a red/orange fantasy groundcover; `grass_10`
  has a dirt path through it (tiles left to right only).
- **Brick and stone** `bricks_wall_07`–`17`, `stone_bricks_wall_03`, `05`–`07`,
  `white_bricks_wall_01`, `roots_bricks_wall_01` (brick overgrown with roots).
- **Wood** `wood_planks_07`, `12`–`26`, `wood_planks_with_sand_01`: floors, walls, docks, crates.
- **Rock and cliff** `cliff_rocks_03`–`09`, `desert_rocks_01`, `lava_rocks_01`, `rocks_with_water_01`
  (stream beds), `ground_stones_02`, `ground_with_rocks_02`–`03`.
- **Sand** `sand_01`–`04`: beaches, shores, desert.

Models from the same site are in `art/models/freestylized/` (trees, bushes, plants, rocks).

## Using them

- In the game every colour texture is 2048 and every normal map 1024, as here.
- Share one atlas per group (village, nature, camp, props); never one 2048 per object.
- Ground, bark, brick and plank textures tile: map them by world size, about one tile per
  2–4 metres, instead of stretching one image over a whole model.
- Godot: import colour as VRAM compressed with mipmaps; import `_normal` with Normal Map on;
  read `_orh` channels in a shader or split them when a material needs separate maps.
