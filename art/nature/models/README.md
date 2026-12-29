# Ironclad • nature models

## 01 · Oak

The oak follows Foundry West's default 7.8 m height and 6.8 m width. Depth is 6.4 m. The origin is at the trunk base on the ground plane. Units are metres with Y up and +Z front.

| Static model | Triangles |
| --- | ---: |
| oak_01_near.glb | 4,000 |
| oak_01_medium.glb | 1,500 |
| oak_01_far.glb | 500 |

## 02 · Pine

This open-grown pine stands 18 m tall with a 10 × 9.8 m crown. The trunk circumference divided by π gives a diameter of 0.60 m at 1.3 m height and 0.75 m at soil level, excluding surface roots. Allow at least 5.3 m from the trunk to nearby structures. The procedural tree was 12.8 m tall and 5.3 m wide. The origin is at the trunk base on the ground plane. Units are metres with Y up and +Z front. The trunk uses bark_06 and the crown uses both long and short needle sprays. Low, outward-sweeping boughs cover the trunk to the root flare in all three meshes.

| Static model | Triangles |
| --- | ---: |
| pine_01_near.glb | 4,000 |
| pine_01_medium.glb | 1,500 |
| pine_01_far.glb | 500 |


Choose one mesh at a time. The LODs are separate assets. Keep the two PNGs beside the GLBs for import. The material uses vertex colour, two-sided cutouts and a 0.43 alpha threshold. Use mipmaps with alpha edge repair and import the normal as linear OpenGL +Y.

## Shared nature material

The 2048 × 2048 sRGB nature_atlas.png and matching 1024 × 1024 nature_normal.png are shared by both trees across all detail levels. The source sheets in art/nature/foliage stay unchanged. The left quarter contains four bark strips, with bark_09 and bark_02 above bark_10 and bark_06. The other three columns hold the following foliage tiles from top to bottom.

| Left | Middle | Right |
| --- | --- | --- |
| Oak sprig | Lime crown | Emerald crown |
| Pine | Fir | Birch |
| Willow | Red maple | Orange maple |
| Pink blossom | White blossom | Ivy |

Bark textures by FreeStylized.com. See LICENSE-FreeStylized.txt. Leaf art from Ironclad's Ember foliage library. Please retain the credit in game credits.

## Review

Godot 4.7.2 renders in previews use the Ember light function with an alpha cutout override. The village shots stage each tree beside Hearthstone Inn for scale. This does not change the map. The GLBs use glTF PBR for portability. No runtime placement, LOD switching, collision or wind code is included.

## Pine variants

The five trees appear in reference order from left to right. Dimensions are in metres. Clearance is the maximum horizontal distance from the trunk to a mesh vertex across all three detail levels, rounded up.

| Model | Form | Height | Crown width | Diameter at 1.3 m | Clearance |
| --- | --- | ---: | ---: | ---: | ---: |
| pine_02 | Snow on open tiers | 18 | 14 | 0.64 | 7.4 |
| pine_03 | Young pine | 12 | 8 | 0.38 | 4.5 |
| pine_04 | Dense evergreen | 18 | 12.6 | 0.60 | 6.8 |
| pine_05 | Narrow, low skirt | 15 | 10 | 0.48 | 5.4 |
| pine_06 | Wide, upswept tips | 18 | 13 | 0.62 | 7.3 |

Choose one GLB per instance. The near, medium and far meshes have 4,000, 1,500 and 500 triangles respectively. The origin is at ground level with Y up and +Z front. Keep nature_atlas.png and nature_normal.png beside the models. All variants use the shared nature material with vertex colours and two-sided alpha cutouts. Snow is static geometry sampling a white point in the atlas at pixel (1264, 720). Preserve that sample if repacking.

Godot previews use the Ember lighting override. The far and medium previews show reduced meshes at full size to make differences visible. Placement and automatic detail switching are outside this art pack.
