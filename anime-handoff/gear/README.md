# plate01 and cape01

The same eight pieces fit Body_male and Body_female. Equip each GLB independently. Each file has one skinned mesh with a matching slot name, one white-base material, flat COLOR_0 colours and smooth normals. No equipment file contains animations or textures.

| File | Triangles | Bones |
| --- | ---: | ---: |
| plate01_head.glb | 1,124 | 76 |
| plate01_shoulders.glb | 636 | 76 |
| plate01_chest.glb | 1,184 | 76 |
| plate01_arms.glb | 1,064 | 76 |
| plate01_hands.glb | 980 | 76 |
| plate01_legs.glb | 1,136 | 76 |
| plate01_boots.glb | 1,072 | 76 |
| cape01.glb | 1,432 | 85 |

The seven plates total 7,196 triangles. The complete set adds 8,628 triangles to the body. The blue and gold forms and colours come from f489e05. The helm and gauntlets are new.

## Binding

The plates use Gear_rig. The cape uses Cape_rig with all nine additional joints weighted. Match the shared bones by name when driving the cape from a body. Keep its nine additional joints on the cape skeleton. The preview uses their local rest transforms and the existing animated mantle bones. Neither weapon socket carries vertex weights.

## Review

The two pieces sheets show one item at a time on each body. The video shows the Run clip at its original speed from front and rear angles. These are software renders of the GLBs.

Godot 4.7.2 imported all eight assets. Bone names, parents and rest transforms matched the corresponding templates. Full-set visibility checks used four views at 420 × 420 over 623 sampled poses per full-detail body across Idle, Walk, Run, Jump, Fall, Land, Attack, Hurt and Down. No exposed body pixels were detected in the final pass. Cape cloth triangles were also checked against legs, leg plates and boots across those poses. Sampling cannot rule out every intersection. Animation blends, independent cape simulation and in-game device performance remain untested.
