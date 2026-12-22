# Warrior equipment bases for Godot 4.7.2

Use one standalone GLB at a time. These alternatives do not switch automatically.

| File | Target triangles | Actual triangles | Height in metres |
| --- | ---: | ---: | ---: |
| Player_anime.glb | 10,000 | 10,035 | 1.834 |
| Player_anime_LOD1.glb | 5,000 | 5,051 | 1.834 |
| Player_anime_LOD2.glb | 2,000 | 1,995 | 1.831 |
| Player_anime_female.glb | 10,000 | 10,221 | 1.822 |
| Player_anime_female_LOD1.glb | 5,000 | 5,149 | 1.822 |
| Player_anime_female_LOD2.glb | 2,000 | 2,109 | 1.821 |

One unit equals one metre. The bind pose faces +Z with soles at Y = 0. Each file has one skinned mesh, one double-sided material, smooth normals and zero textures. COLOR_0 uses linear RGB converted from the approved sRGB swatches, with a white base multiplier. The face uses coloured geometry.

The 75 joints, hierarchy, inverse binds and clip data come from godot/next/modules/actor-motion/Player.glb retrieved from the default GitHub revision because the development checkout lacked that folder. All six models are unarmed. RHand and its child Blade keep their original transforms for separately equipped weapon models. No vertices use Blade. Both bodies include fitted navy shorts. The female base also includes a fitted navy athletic top. Armour, weapons, cape, skirt, gloves and footwear are absent. The original equipment bones remain available.

Idle, Walk, Run, Jump, Fall, Land, Attack, Hurt and Down are present in every file. Front, side and back previews use the bind pose. Attack shows 0.248 seconds into the 0.62-second clip. Previews are software renders of the exported geometry with simple preview lighting.

## Verification

Godot 4.7.2 GLTFDocument loaded all six assets. The case-sensitive Blade bone is a direct child of RHand with a local rest offset of (0, -0.048, 0.026) metres. Godot returned identical RHand and Blade transforms for each male and female pair across 623 poses from all nine clips. Node and animation data matched the source after accounting for accessor renumbering. Checked unit normals, normalized weights, index bounds and dimensions. Triangle intersection checks confirmed that both arms, legs, hands and feet stayed connected at 623 sampled Godot poses per version. Item fit, clip transitions, gameplay and device performance remain untested. The development checkout lacks tools/modules.py, so module validation was unavailable. No game module was added.
