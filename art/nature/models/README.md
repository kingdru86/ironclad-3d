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

## Birches

Three models in metres, Y up and +Z front. Each origin sits at the centre of the base. Width is the X extent. [The comparison](previews/birches_front.png) shows the trees at the same scale. Individual previews frame each tree separately.

| ID | Study | Height | Width | Near wood triangles | Near foliage triangles |
| --- | --- | ---: | ---: | ---: | ---: |
| birch_04 | River birch, three stems in summer | 18 m | 11 m | 1,600 | 2,400 |
| birch_05 | Black birch in autumn | 18 m | 11.6 m | 1,300 | 2,700 |
| birch_06 | Parkland Pillar white birch in autumn | 12 m | 2.5 m | 1,100 | 2,900 |

The river birch follows the supplied dimensions. The other two sizes are estimates. Each tree has three independent GLBs. Choose near (4,000 triangles), medium (1,500), or far (500). The far crowns are simplified for distance.

Keep nature_atlas_b.png (2048 square) and nature_normal_b.png (1024 square, OpenGL) beside the GLBs. All three use the same atlas as the silver birch study. Bark uses FreeStylized.com bark_09 and bark_10. Retain the included licence. Seasonal colours are stored as vertex colours. Preserve vertex colour multiplication, double-sided rendering and a 0.43 alpha cutoff. The previews use the Ember light function in Godot 4.7.2. No runtime seasonal changes, wind, detail switching or map edits are included.

## Mature weeping willows

Godot 4.7.2 review with Ember lighting. In the [comparison](previews/willows_front.png), the left tree is willow_01 and the right tree is willow_02. The studio renders use the same scale.

| Model | Form | Height | Width | Depth | DBH | Trunk at soil | Placement radius |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| willow_01 | Babylon | 10.5 | 14 | 13.5 | 1.08 | 1.512 | 7.7 |
| willow_02 | Golden | 15 | 12.5 | 12 | 1.04 | 1.456 | 6.8 |

Dimensions are in metres. Trunk diameter equals cross-section perimeter divided by π, excluding surface roots. DBH is taken at 1.3 m. Both trunks widen by 40% at the ground. Placement radii include all detail levels. Both crowns exceed the original village footprint. The foliage hangs unevenly, with some sprays reaching close to the ground.

Y up, +Z front, origin at soil level. Use one GLB per instance. Near, medium and far contain 4,000, 1,500 and 500 triangles. The far meshes use fewer, larger sprays. Retain vertex colours, double-sided alpha cutouts and the 0.43 cutoff. Keep nature_atlas.png and nature_normal.png beside the GLBs. These are the existing shared nature maps. Bark by FreeStylized.com. Retain the supplied licence.

Static art only. No gameplay changes, wind controller or automatic detail switching included.

## Thyme and yard shrubs

The [Godot comparison](previews/shrubs_front.png) shows five plants in the order below. Dimensions are in metres. Each model has a centre base origin, Y up and +Z front.

| Asset | Form | Width × height × depth | Near / medium / far triangles |
| --- | --- | --- | --- |
| thyme_01 | Spreading thyme | 0.56 × 0.245 × 0.49 | 4000 / 1499 / 500 |
| bush_01 | Rounded fine foliage | 1.02 × 0.84 × 0.99 | 3998 / 1500 / 500 |
| bush_02 | Broadleaf | 1.16 × 1.00 × 1.04 | 3998 / 1500 / 500 |
| bush_03 | Upright tapered shrub | 0.98 × 1.34 × 0.93 | 4000 / 1500 / 500 |
| bush_04 | Pink flowering shrub | 1.23 × 1.13 × 1.16 | 3952 / 1462 / 478 |

Choose one mesh per instance. Keep nature_atlas.png and nature_normal.png beside the GLBs. Use vertex colours and two-sided alpha cutouts. Godot previews use Ember lighting. The models are static art with no automatic placement or gameplay changes. Bark from FreeStylized.com. Retain the supplied licence.

## Pumpkin vine row

A repeatable four-metre pumpkin bed based on the three fruit anchors in Foundry West crops.gd. Place at the soil centre with +Y up and +Z forward. Repeat every 4 m along local Z. Allow 0.81 m either side of the centreline for all detail levels. Height is approximately 0.46 m.

Use one GLB per placement. Near, medium and far are 3,600, 1,500 and 500 triangles. Keep the existing nature_atlas.png and nature_normal.png next to the GLBs. This study uses the ivy tile as a substitute for pumpkin foliage. Retain vertex colours, double-sided rendering and alpha cutouts. Bark credits from the shared atlas are included.

The previews use Godot 4.7.2 and Ember lighting. Static art asset only. No change to the live farm or harvest logic.
