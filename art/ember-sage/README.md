# Ember Sage · character art test

Open **near/ember_sage_male.glb** or **near/ember_sage_female.glb** for the complete outfit. The matching files under **lod/** use reduced geometry. The forward direction is +Z, Y is up and distances are in metres. The origin is on the floor.

| Dressed character | Hair | Near triangles | LOD triangles |
| --- | --- | ---: | ---: |
| Male | Spark | 26,958 | 5,540 |
| Female | Tide | 28,390 | 5,736 |

The female body measures **1.68 m** from sole to crown in both detail levels, excluding hair and headwear. The unchanged male body measures 1.817 m. The female body and dressed files apply a uniform scale of 1.68 / 1.817 (about 0.924601) above the shared rig at the FemaleHeight node. When assembling from parts, use that scale once on the character root. Clothing and hair remain in shared bind space. The test does not change gameplay collision or reach.

Each assembled file contains the visible head and neck, one hair mesh and seven outfit meshes on one shared skin. Covered body geometry is omitted. The standalone body files contain the complete base in a fitted underlayer. For modular use, hide the covered regions before equipping the matching outfit. Both hairstyles work with the same head joint.

Each detail folder includes both bodies, hair_spark, hair_tide and the cloth02 head, shoulders, chest, arms, hands, legs and boots as standalone GLBs. The assemblies also carry the original Idle, Walk, Run, Jump, Fall, Land, Attack, Hurt and Down clips.

## Material and integration

The 1024 × 1024 ember_sage.png atlas is embedded identically in each portable file. Use one shared copy when integrating. The material multiplies the sRGB atlas by linear vertex colors. Trim samples white and stores #FEC639 converted to linear RGB. For rarity swaps, compare in sRGB with the existing tolerance.

This is an isolated art study. The current wardrobe combines vertex colors and geometry but discards UVs and substitutes its own material. It will need to preserve TEXCOORD_0 and the atlas for the painted face, locks and textile patterns to appear. The assembled GLBs show the intended material directly.

## Checks

The 26 GLBs passed Khronos validation. Joint names, hierarchy and inverse bind matrices were checked against both LOD1 reference bodies. Godot 4.7.2 imported both assemblies at both detail levels. Each of the nine clips was sampled at five times per assembly and each clothing mesh passed the trim check. This does not cover every pose for clipping, automatic LOD switching or device performance.

The preview sheets use the exported meshes in Blender in the rest pose. Head studies omit the hat and show front, three-quarter and profile views. The revised face geometry uses a broader male jaw and a narrower female chin, with shaped cheeks, eye sockets and nose bridges at both detail levels.
