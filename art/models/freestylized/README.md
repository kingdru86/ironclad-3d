# FreeStylized model packs

From **FreeStylized.com**, free for commercial and non-commercial use; credit "FreeStylized.com"
(see `LICENSE-FreeStylized.txt`). Source art: outside the game project, so nothing here ships
until a module imports what it uses.

## nature/ (Starter Nature Pack, Foliage Kit 1)

`FBX/`: `F1_Tree1`–`4` (about 6–7.5k triangles, 9–12 m wide), `F1_BushLow/Mid/High` (under 1k),
`F1_LowGrass/MidGrass/HighGrass`, `F1_Flower1`–`5` and `F1_Foliage1`–`5` (singles and `Patch`
clumps, a few dozen triangles each). Metres; FBX, which Godot imports directly.

`Textures/`: `F1_Leaves_Map1.png` is a white leaf-shape cut-out (512): the colour comes from the
material, so tint it (green, autumn, blossom). Each tree has two parts: the mesh named
`F1_L<n>` is the leaf cards, the mesh named after the tree is the trunk (bark, with vertex
colours as shading). `F1_Foliage_Map1.png` (2048, with alpha) colours the plants and flowers.
`Bark1/`, `Grass1/`, `Ground1/` are the pack's own bark, grass and ground (`ground_m_ao_h_r`:
metallic, AO, height, roughness).

## rocks/ (Rocks 1, Asset Pack 2)

`FBX/`: `AP2_Rock1`–`17`, each with `_LOD0`/`_LOD1`/`_LOD2` (60 to 3.3k triangles at LOD0; 0.7 m
pebbles to 8 m cliff pieces). `Textures/`: shared `AP2_Rocks_BaseColor` (plus `V2` and `Clean`
variants, and versions with smoothness in alpha), OpenGL normal map, roughness, and colour masks
for dirt and gradient tinting. `Rocks1_AP2.blend` is the Blender source.

DirectX normal maps, Unity and Unreal packages are left out (Godot uses the OpenGL normals).
