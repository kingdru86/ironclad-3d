# Character Base Models for Godot 4.7.2

Use one standalone GLB at a time. These alternatives do not switch automatically.

| File | Target triangles | Actual triangles | Height in metres |
| --- | ---: | ---: | ---: |
| Body_male.glb | 10,000 | 10,035 | 1.834 |
| Body_male_LOD1.glb | 5,000 | 5,051 | 1.834 |
| Body_male_LOD2.glb | 2,000 | 1,995 | 1.831 |
| Body_female.glb | 10,000 | 10,221 | 1.822 |
| Body_female_LOD1.glb | 5,000 | 5,149 | 1.822 |
| Body_female_LOD2.glb | 2,000 | 2,109 | 1.821 |

One unit equals one metre. The bind pose faces +Z with soles at Y = 0. Each file has one skinned mesh, one double-sided material, smooth normals and zero textures. COLOR_0 uses linear RGB converted from the approved sRGB swatches, with a white base multiplier. The face uses coloured geometry.

Each model has 76 bones. The original 75 joints, hierarchy, inverse binds and clip data come from godot/next/modules/actor-motion/Player.glb retrieved from the default GitHub revision because the development checkout lacked that folder. All six models are unarmed. RHand and its child Blade keep their original transforms for separately equipped weapon models. The new BladeL bone is a direct child of LHand with the same local rest offset as Blade. It follows the left hand without a separate animation track. Neither attachment has vertex weights. The GLB skin appends BladeL at joint index 75. Godot 4.7.2 imports it before LGuard, shifting subsequent indices. Look up bones by name. Both bodies include fitted navy shorts. The female base also includes a fitted navy athletic top. Armour, weapons, cape, skirt, gloves and footwear are absent. The original equipment bones remain available.

Idle, Walk, Run, Jump, Fall, Land, Attack, Hurt and Down are present in every file. Front, side and back previews use the bind pose. Attack shows 0.248 seconds into the 0.62-second clip. Previews are software renders of the exported geometry with simple preview lighting.

## Verification

Godot 4.7.2 GLTFDocument loaded all six assets. The case-sensitive Blade bone is a direct child of RHand with a local rest offset of (0, -0.048, 0.026) metres. Godot returned identical RHand and Blade transforms for each male and female pair across 623 poses from all nine clips. BladeL followed LHand in all 623 samples per file, and all 75 original bones retained identical sampled transforms. Checked unit normals, normalized weights, index bounds and dimensions. Triangle intersection checks confirmed that both arms, legs, hands and feet stayed connected at 623 sampled Godot poses per version. Item fit, clip transitions, gameplay and device performance remain untested. The development checkout lacks tools/modules.py, so module validation was unavailable. No game module was added.

## Equipment skeletons

Use `rigs/Gear_rig.glb` for the 76 shared bones. The grip origins in the character’s rest pose are (−0.270, 0.780, 0.053) metres for Blade and (+0.270, 0.780, 0.053) for BladeL. Both have the same orientation, with +Z forward. BladeL has no animation track of its own.

Use `rigs/Cape_rig.glb` for the same 76 bones plus nine cape joints. The template uses three chains under UpperChest, named Cape_L_1 through Cape_L_3, Cape_C_1 through Cape_C_3 and Cape_R_1 through Cape_R_3. Joint 1 sits at the shoulder line. These are provisional placements for fitting a cape mesh.

Both templates contain skeletons only. No gear or cape meshes were supplied. Godot 4.7.2 imported 76 and 85 bones respectively. All shared global rest transforms matched the six bodies by bone name.

## Already in the game

These handoff files were wired into the client, so only the game copy is kept:

- `gear/plate01_hands.glb` → `godot/next/modules/appearance/gear/models/plate01_hands.glb`
- `gear/plate01_shoulders.glb` → `godot/next/modules/appearance/gear/models/plate01_shoulders.glb`
- `Body_female_LOD1.glb` → `godot/next/modules/appearance/bodies/female_lod1.glb`
- `gear/plate01_head.glb` → `godot/next/modules/appearance/gear/models/plate01_head.glb`
- `gear/cape01.glb` → `godot/next/modules/appearance/cape/models/cape01.glb`
- `Body_male_LOD2.glb` → `godot/next/modules/appearance/bodies/male_lod2.glb`
- `Body_female_LOD2.glb` → `godot/next/modules/appearance/bodies/female_lod2.glb`
- `gear/plate01_legs.glb` → `godot/next/modules/appearance/gear/models/plate01_legs.glb`
- `gear/plate01_boots.glb` → `godot/next/modules/appearance/gear/models/plate01_boots.glb`
- `Body_male_LOD1.glb` → `godot/next/modules/appearance/bodies/male_lod1.glb`
- `gear/plate01_arms.glb` → `godot/next/modules/appearance/gear/models/plate01_arms.glb`
- `gear/plate01_chest.glb` → `godot/next/modules/appearance/gear/models/plate01_chest.glb`
