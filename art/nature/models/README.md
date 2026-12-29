# Ironclad • nature models

## 01 · Oak

The oak follows Foundry West's default 7.8 m height and 6.8 m width. Depth is 6.4 m. The origin is at the trunk base on the ground plane. Units are metres with Y up and +Z front.

| Static model | Triangles |
| --- | ---: |
| oak_01_near.glb | 4,000 |
| oak_01_medium.glb | 1,500 |
| oak_01_far.glb | 500 |

## 02 · Pine

The pine matches Foundry West's 12.8 m height and 5.3 m width. Depth is 5.25 m. The origin is at the trunk base on the ground plane. Units are metres with Y up and +Z front. The trunk uses bark_06 and the crown uses both long and short needle sprays. Low, outward-sweeping boughs cover the trunk to the root flare in all three meshes.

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
