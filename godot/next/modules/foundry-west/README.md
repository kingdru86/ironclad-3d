# Foundry West 1.29.0

Optional client exploration module for the two central row sectors of Sharktooth Island.
Install the directory and list its manifest in modules/modules.json after core-world.
Disable or remove its catalog entry before restarting to restore the original small world.
No account data, migrations, server permissions or network actions are added.

## World contract

The first enabled world_environment provider in catalog order with
build_environment(root: Node3D, environment: Environment) owns the scene for the
session. Parent generated objects to root and return a Rect2 of local X/Z
movement bounds. Optional build_map(hud, player, status) mounts a survey on
each entry to play. HUD children are discarded with the game screen.
Change providers at restart, not mid-session.

## Exploring

Spawn at Foundry City center. Travel west along the main road through the
gate at local x = -197. Cross into sector_2_3 at x < -250 and turn north
at x = -500 to enter the mill. North is negative local Z. The circular map
stays north up, showing the camera bearing and sector pair above island
coordinates referenced to the southwest corner. The city contains 54 lots,
42 with accessible ground floors including six guildhalls. The mill and
granary are additional buildings. Residential ground floors use procedural furnishing. The cellar
dungeon, gameplay services and server enforcement of safe areas are pending.

Both adjacent sectors stay loaded. Static geometry uses district batches,
with smaller, distance-culled grass batches. surface.gdshader uses a seeded
noise texture, per-instance material IDs and a shared wind phase. Only foliage
and crop vertices sway. Static trunks and generated hillside collision remain fixed.
The wider island, streaming and device-specific performance tuning are future work.

Run from the repository root with a clean test user data directory:

    godot --headless --fixed-fps 60 --path godot/next --script modules/foundry-west/test.gd

The test boots with the pack disabled and enabled, checks the map rim, drives
the player through the west gate, and checks the perimeter, hills and doorway.
Use a rendered client to check wind and material appearance.

## 1.1.0 • Short grass

The base terrain, meadow strips and both hills share a dedicated 1024²
turf material with 2 m repeats in world XZ. Albedo is sRGB. Normal is
OpenGL +Y and roughness uses the red channel. Keep mipmaps and texture
repeat enabled. Wind remains on the separate blade geometry. To inspect
the tile under the player, walk north from the west road toward the mill.

## 1.2.0 • Close-range detail

NearGrass streams a deterministic 7 × 7 window of 4 m cells around the camera.
Each unobstructed square metre averages 12.25 tufts of 24 tapered blades plus
64 shorter blades per tuft within 4.6 m. Short blades fade by 7.6 m and tall
blades by 11.6 m. Geometry is limited to designated lawns and field margins.
The hillside still uses only the tiled turf. Crop beds, the mill path and
building footprints are excluded. The wind shader anchors blade bases and
the patches have neither collision nor shadow maps.

Trunks use tapered meshes and cylindrical colliders. The shared surface shader
adds bark furrows and distance-limited normal detail on timber, masonry,
plaster, paving, roof tiles, vegetation and dirt. These procedural details
are part of the scene material, not separate production texture packs.

## Tree library

trees.gd combines nine broadleaves (oak, maple, birch, willow, poplar,
elm, cherry, beech and aspen) and six conifers (pine, spruce, cedar, fir,
larch and cypress) with spiral, forked,
windswept, low spreading, upright, umbrella, twin leaders, pendant,
storm pruned and old growth branching. Each of the 150 recipes
controls limb count, pitch, distribution and colour. Each form has a stable
one-based code on the collider. Geometry maps it to a shared material family
and form in the green instance channel.
The trunk mesh flares over its roots. Collision is a simple cylinder.

The original 512² canopy.png packs four seamless linear detail masks in
RGBA (oak lobes, maple points, birch leaves and needle sprays). One repeat
is approximately 1.52 m for broadleaves and 1.05 m for conifers. Project
in three axes and keep mipmaps on. Alpha contains needles, not opacity.
Grain and flaking bark wrap around each trunk once in U, with variation
by form. These masks drive live lighting through surface gradients.

At close range a shell of folded leaf or needle geometry follows the gust
on each crown. Each species shares a single shell mesh. Shells shrink into
the canopy from 16–23 m and the renderer culls their grouped instances
beyond 34 m. Shadows come from the larger crowns. Keep the mask and shell
together for close views. The bark shader curves fibre around knot rings
and uses short horizontal marks on birch.

## 1.3.0 • District, road and field detail

Apply the same close, gameplay and distance checks to each world addition.
Inspect edges and surface response from nearby, check routes and doorways
at the default camera distance and verify silhouettes at 10–40 m. Keep
the terrain, props and buildings readable as the sun changes. Preserve
collider clearances and batch repeated geometry. Verify frame times on
target hardware before raising draw distances.

The central roads are paved. The west road, mill drive and field margins
blend on the same turf using metre-space noise and surface gradients.
The shared Geometry.FIELDS array locates the plots for planting, soil
and grass exclusion. Field fronts have rail collision with a central opening.
The 512² wheat mask encodes stalks and seed heads across 2 m horizontally
and roughly 1 m vertically. Rows repeat it on crossed strips. The wind
moves their upper vertices. They use alpha scissor, no shadow pass, and
24 m batches culled at 135 m. This is visual planting only.

Buildings share masonry, shutters, vents, roof edges, ironwork and
floorboards. Open doorways retain a 1.6 × 2.5 m opening. Porch posts,
freight crates, barrels and fences have collision. Trim is visual.
Window panes use a lightweight view-angle tint. Brick, slate, timber and
iron detail is procedural and does not require screen-space reflections.

## 1.4.0 • Woodland and crops

Version 1.4.0 placed 201 oaks, 201 maples, 198 birches, 489 pines
and 489 spruces. Version 1.6.0 supersedes these counts. Form IDs 1–25 keep the original meaning. IDs 26–50
repeat the species order for the five new forms. Western groves use
seeded placement on the terrain triangles. Check the main road, mill
drive and field entrances after changing the layout.

The eight plots use crops.gd BEDS in west-to-east order, north then
south. Corn grows to about 2 m with long folded leaves, ears and tassels.
Soybeans grow to about 0.8 m with trifoliate leaves and hanging pods.
Wheat is about 1 m tall. Walk north from the west road at local X of
-305, -420 and -565 to inspect corn, wheat and soybeans respectively.
Corn and soybeans use procedural four-metre row meshes, switching to
simplified geometry at 39 m per batch and disappearing at 135 m.
The crops are scenery. No harvesting or inventory changes are included.

## 1.5.0 • Six field crops

Walk west from Foundry along the main road. The plots are arranged as follows.

| Local X (m) | North | South |
| --- | --- | --- |
| -305 | Corn | Tomato |
| -420 | Wheat | Cotton |
| -565 | Soybean | Cantaloupe (west), watermelon (east) |
| -680 | Pumpkin | Potato |

Tomatoes carry red fruit on hanging stems (1.28 m plants). Cotton has
broad leaves and cream bolls (1.12 m). Potatoes have violet flowers above
low leaves (0.56 m). Tubers remain underground and are not modeled.
These are visual crops only. All three use the existing wind and distance
limits. Keep PLANTS indices and HEIGHTS aligned with the vertex shader.
The UV.y tags 3, 4 and 5 identify fruit, cotton and blossoms in both meshes.

## 1.6.0 • Fifteen tree types

The original population of 526 is distributed across 280 broadleaves and
246 conifers. The later spacing and hillside placement checks remain active.
Each type has ten forms, with the first 50 IDs unchanged. Each block of
50 IDs encodes five species in two passes of five forms. Use
Geometry.tree_species(code) to decode the collider. Keep LEAF_FAMILY
and the foliage widths aligned with the order of Trees.SPECIES.
The module test checks all 150 IDs in the live scene and 15 foliage meshes.

## 1.7.0 • Vine crops

The table above reflects the current planting plan. Nine crops occupy eight
plots. From the west road, look south at X -585 for cantaloupes and -545
for watermelons. Look north at -680 for pumpkins. Alternating rows rotate
180 degrees to stagger fruit. Each four-metre segment has three fruits.
The near and distant meshes share fruit positions. Wind moves leaves only
on these vines. UV.x stores fruit longitude and UV.y packs a material ID
(6 to 8) with latitude scaled to 0–0.4. The rind shader uses those coordinates
for netting, stripes and grooves. This is scenery without harvesting.

## 1.8.0 • Four visual growth stages

All nine crops progress through seedling, vegetative, developing and mature
stages. Each crop occupies four staggered bands, including each half of the
melon plot. Near and distant instances carry the same offset in the blue
custom data channel. UV.y tag 9 marks stems supporting flowers or fruit.
The two crop shaders share growth.gdshaderinc for sizing and stage selection.

For preview, growth.gd checks device Unix time once per second. STAGE_SECONDS
defaults to 300. The 20-minute cycle repeats automatically and reopening the
client resumes the current phase without writing a save. Devices with clock
skew can disagree. This visual cycle grants no items. Before enabling harvest,
replace it with server-owned planting and maturity state, validate range and
eligibility on the server, and award inventory and mark harvested atomically.

## 1.9.0 • Ten plant forms per crop

Each four-metre batch instance carries a deterministic starting profile in
custom alpha. The row seed selects a stride coprime to ten, so each run of
ten segments uses every profile. UV2 stores a local root or wheat-strip
pivot. The shader varies individual plants around those pivots. Vines vary
as connected runners, tapering their displacement to zero at segment ends.
The same profile and anchors apply to near and simplified row meshes.

The ten width, height, lean and twist profiles live in growth.gdshaderinc.
Adjust them there within the crop culling margin. UV.y values 1 through
1.4 encode leaf length for side veins. Corn adds husks, tomatoes have
rounded shoulders and green caps, and cotton uses finer surface grain.
Wheat blade density and grain highlights vary across the strips. These are
visual variations of the same crops, with no changes to yield or inventory.

The scene test checks the 360 crop, section and profile combinations and
matching distance anchors. Check the appearance in Compatibility rendering
and measure frame times on a phone before increasing geometry further.

## 1.10.0 • Residences and western weather

Housing.plan(kind, form) generates 15 families with 15 ground plans each.
The room list uses metres from the front face. Each wing opens onto the
central hall. Housing.furnish builds partitions, door openings, rugs and
room-specific fixtures. The city selects 24 plans and adapts their wings
to the existing lot dimensions. Upper levels remain facades. Doors at
accessible entrances swing automatically for nearby players. These are
visual triggers without locks, access control or collision on the panel.

Building finishes include ashlar, brick, pine, shiplap, logs, iron,
board and batten, cedar, limewash and fieldstone. The surface shader
also handles divided glass and paving. Ground variation uses world
coordinates and the existing material maps. Five soils blend between
dry and damp, and masonry and brick each support five bonds with a
second worn treatment. These are procedural variations of shared assets.

From the west road turn north near x = -415 to find the pond at z = -205.
The level basin uses shallow-water wave dispersion, wind ripples and a
shore fade. Water is visual only. The terrain remains walkable underneath.
Moving cloud cover and the sun use the scene sky. Willow sprays, grass,
farm plants and undergrowth use a common wind phase. The 15 bushes,
15 shrubs and 30 flowers each have ten seeded forms. SkyBirds generates
one intermittent flock at a time from 15 species with ten forms each.

The module scene test builds every nominal house plan and checks unique
room arrangements, doors, corridor clearance, the live siding palette,
plant form coverage and bird meshes. Use a rendered run to verify wind
and reflections. Headless checks cannot validate their appearance.

## 1.11.0 • Close-range material detail

The Compatibility shaders reuse the existing mipmapped grain and grass
textures. Timber grain bends around knots on siding, shutters, furniture
and moving doors. Door grain uses local UVs so the pattern follows the
hinge. Glass uses the reflected view direction to tint the panes. This
does not sample the screen. Road grit, stone inclusions, irregular mortar,
plaster, oxide and roof lips contribute to the surface response.

Tree sprays store distance from the centre fold and position along the
leaf in UV2. Keep both halves aligned when editing foliage.gd. The first
UV still holds tint. Crops, grass, flowers and wheat use their existing
coordinates. Fine lines fade with distance or projected size. Small wave
normals and high cloud detail move with the existing weather. There are
no new texture downloads, save formats or gameplay dependencies.

Run the scene test and compare close and distant views in the Compatibility
renderer. Extra fragment work, especially on dense vegetation, needs
profiling on target phones.

## 1.12.0 • Cottage rows, South Paddock and sun glints

Six named, furnished houses face inward from local z = ±57 at
x = -117, -67 and 67. Their entrances have brick courts, stave barrels,
signage and capped chimneys. The two western farm buildings remain
outside the city count. All new footprints feed the existing survey.

From spawn go south to z = 46, then west to x = -24 for South Paddock.
The original paddock housed two horses and four sheep. See 1.13.0 for the expanded roster. Bodies and necks use
separate procedural meshes with a shared coat shader. Animation pauses
beyond 70 m. The fence has collision. Animals are passive scenery without
AI navigation, damage, loot, mounts or persistent state.

At the pond, look southwest from the northeast bank toward the reflected
sun. Four gravity waves contribute to signed height and surface slope.
The light shader uses the half vector, actual sun attenuation and crest
height to concentrate reflection on raised facets. Other viewing angles
can show very little glare. Rendering is visual only.

## 1.13.0 • Farm companions and resident birds

South Paddock houses a horse, donkey, sheep, cow, goat, pig, alpaca,
rabbit, farm dog and barn cat. The STOCK table sets placements, size,
coat, neck proportions and feeding range. Mesh sections share a builder
with the birds. Bodies remain anchored. Head turns and feeding poses run
near the camera. These are passive visual animals without interactions.

The roaming flyovers remain independent. ResidentBirds adds one local
actor for each species with an authored 28-second loop. Swallows, swifts,
kestrels, crows, pigeons and doves use the north paddock rail. Ravens,
hawks, ospreys, eagles and kites forage along the west road. At Mill Pond
look for a gull, mallard and goose swimming on separate circuits, and a
heron wading along the shallow south edge. Flight transitions fold the
wings and reveal feet. Water positions follow the mean level with a small
bob. These paths do not simulate buoyancy or autonomous obstacle avoidance.

Routes outside 90 m pause rendering and pose updates. The scene test
samples two cycles per resident, including height, continuity and habitat,
and builds all 150 bird forms. Check performance on mobile before increasing
the number of active animals.

Scale checks sample front shoulders in the local mesh and transform them
to metres. Species-specific acceptance bands are in check_stockyard().
They are art targets for this population, not a biological growth model.
Fence tests sweep 27 head poses per animal against the inside rail limits.
The shared grain sampler supplies short guard hairs, fleece curls, hide
mottling and tabby markings. Resident birds have feather detail and
overlapping coverts. Distant flyovers retain vertex-colour materials.

## 1.14.0 • Coat, fleece and plumage

The paddock uses smooth cross sections along the torso, legs, neck and
muzzle. Sheep and alpaca fleece varies the outline of the same surface.
Each profile starts and ends with a zero-radius station. The mesh builder
interpolates neighbouring stations, computes smooth normals and shares
vertices within each animated part.

Coats use directional guard hairs, curls, countershading and a soft rim.
The shared fibre shader perturbs the surface normal with small-scale
relief. Fine patterns fade over distance. Resident birds add rounded
necks, overlapping primaries, feather shafts and species-specific bills.
Overhead flights use simpler geometry. There are no strand particles,
extra paint maps, screen-space passes or changes to movement timing.

Check with the module scene test for mesh and gameplay regressions.
Verify detail with a rendered Compatibility run. Profile actual mobile
devices separately before changing draw ranges.

## 1.15.0 • Daylight and surface response

World providers can optionally implement configure_lighting(parent, sun,
environment) after build_environment. Foundry West attaches Daylight to
the session root and reuses the core directional light. One local preview
day takes 24 minutes and starts at 10:00. This visual clock has no effect
on crop progression or server time. set_hour accepts fractional hours.

A rotating directional source changes shadow angle and length. It fades
to zero before changing over to cool moonlight. The same phase controls
sky, ambient and fog colours. Two shadow cascades cover the first 48 m.
Near grass, flowers, crops, foliage, birds and animals cast two-sided
shadows. Distant simplified crop meshes and the water plane do not cast.
Water receives light and shadows and responds to the current sun angle.

Leaf ribs, kernels and blade ridges use filtered normal detail. Surface
roughness controls highlights on masonry, metal, timber, glass and plants.
Curved ears, irises, lashes, mane strands, rounded wing and tail feathers
use the existing animation pivots. No new texture downloads are required.
Check cost on target hardware, particularly near dense fields.

## 1.16.0 • Wildlife encounters

Take the west road and turn along the grassy corridors between fields.
Local X/Z homes and distances in metres are configured in wildlife.gd.

| Species | X | Z | Warning | Pursuit |
|---|---:|---:|---:|---:|
| Brown bear | -362 | -122 | 10 | 5 |
| Wild boar | -362 | 108 | 8 | 4 |
| Timber wolf | -622 | 115 | none | 17 |
| Cougar | -622 | -110 | none | 20 |

Defensive animals face the player and raise their heads for at least 1.2 s
before pursuing. Back away beyond the warning radius to disengage before a
charge. Hunters pursue immediately. All four lunge and recover, then return
when the player escapes. Distances use horizontal proximity within open
habitats bounded to ±10 m X and ±29 m Z from home. No obstacle sensing.
Keep homes on flat, clear ground when editing the roster.

These are local visual encounters only. No collision with animals, hit
validation, replicated state, HP changes, drops or persistent data. The
server must own gameplay outcomes when world transport becomes available.
The existing Foundry West test covers warning, withdrawal, pursuit,
strike, recovery and return. Removing the pack removes the encounters.

## 1.17.0 • Articulated wildlife

Each animal now has two-link legs with a separate paw or split hoof. Distance
sets the gait phase, with staggered walking contacts and diagonal pairs at
speed. Paw clearance is relative to the flat habitat plane. This is a
procedural gait, without slope adaptation or world-space foot locking.
Breathing, shoulder hair, tail swing, blinking and ear flicks run on visible
actors. Warnings lift the head and lunges animate the lower jaw. Coat
geometry is seeded by species and built once. No change to encounter rules,
server authority, module dependencies or persistence.

Run the Foundry West test above to exercise the four species. It also checks
foot clearance and jaw articulation through pursuit, strike and recovery.
For visual review approach along each habitat lane, back away during a
warning, then approach again and watch the transition into pursuit.

## 1.18.0 • South Paddock horse

The bay horse uses a 45-joint skeleton with a short walking circuit, grazing, pawing, alert poses, idle breathing and tail swishes. Visit the fenced paddock at X -24, Z 56. Trot and Gallop remain available in the GLB for open spaces. This decorative animal pauses when the camera is more than 70 m away. The other nine stock species retain their procedural animation.
## 1.18.0 • Wildlife roster

The four original encounters are part of 40 wild mammal species in species.gd.
Each has six procedural forms sharing a body profile and animation rig.
The builds vary in height, girth, neck reach, coat tint, ear or horn size,
tail length and seeded shoulder hair. Some species share silhouettes.
The count excludes livestock and birds. Negative warning distance selects
flight, zero selects pursuit and a positive value selects defensive behavior.
These remain visual encounters without networked damage or rewards.

The order of SPECIES maps to ten sites per lane, from north to south,
at local X -362, -622, -482 and -738. Keep this order when editing existing
sites. Two sites near the mill shift east five metres. Each site rolls one
form at world construction and retains it when revisited in the same world.
The pack creates at most one nearby animal per physics tick within 75 m
of home and releases it beyond 95 m. Movement stays within 7 m laterally
and up to 29 m along each lane, clipped to the clear banks at |Z| 19–149.
The original 1.16.0 bounds and always-resident roster are superseded.

Refinement increases the six-interval torso loft from 18 sides and three
steps to 36 sides and six steps (+1,908 triangles). Neck and muzzle each
gain 46 triangles. The lower-resolution option in Beast.setup is a test
reference, not a runtime distance switch. Run both tests from godot/next:

    godot --headless --fixed-fps 60 --script modules/foundry-west/test.gd
    godot --headless --fixed-fps 60 --script modules/foundry-west/test_species.gd

The latter compares all 240 mesh pairs, exercises encounter responses,
and checks streaming. Device-specific frame times remain unmeasured.

## 1.19.0 • Infected animals

In online play the monster_visuals provider builds 40 wild mammal,
10 stock and 15 bird counterparts. Actor Motion supplies one extra
infected Rust Hound. Carrion already has its own combat model. The
server chooses each encounter. Healthy scenery, pasture routines and
local exploration remain independent of combat and work offline.
Animals do not transform or move into the city paddock.

The infection shader uses local-space mottling, cuts, and surface relief.
Wild animals reuse the six body builds, selected by stable spawn ID, and
animate from replicated displacement. Local AI never drives a combat body.
Bird wings and dives are visual. The horse uses its imported skeleton.
Other stock use a simple neck lunge and body bounce. All animal kinds
use existing hit, XP, death and respawn handling. No new loot tables.
Run tests/combat_client_test.gd from a full checkout for the snapshot test.

### Infected gait

Infected wildlife opts into reduced paw clearance on one side, a stiff neck and quieter torso motion. Infected birds use unequal wing strokes. The horse uses filtered skeletal clips, while other livestock use a body-only shuffle shader driven by distance. The shader defaults to zero displacement on other meshes. Run `godot --headless --script tests/undead_gait_test.gd` from godot/next to check both motion systems.

### Infected appearances

The optional monster_appearance(code, id, look) contract keeps the server slot ID separate from eight cosmetic presets. The original monster_visual(code, id) remains available. Each preset combines a different tint and wound mask with anatomy-specific damage.

| Look | Wildlife | Livestock and birds |
|---|---|---|
| 0 | Empty socket | Lost eye |
| 1 | Lost hind paw | Short hind leg or damaged wing |
| 2 | Lost lower foreleg | Short foreleg or severely damaged wing |
| 3 | Missing shoulder fur | Bare patches |
| 4 | Pale healed scars | Pale healed scars |
| 5 | Torn ear and deep cuts | Deep cuts |
| 6 | Short tail | Dark mottling or wing damage |
| 7 | Missing ear and open wounds | Extensive wounds |

The horse uses skeletal equivalents. Local coordinates anchor wounds on rigid parts, and UVs anchor them on skinned models. Lighting changes the appearance of the scar edges and wet tissue through normal and roughness variation. These are cosmetic changes. No additional collision bodies, wound textures per actor or gore particles are needed.

Run `godot --headless --script modules/foundry-west/test_injuries.gd` from godot/next for all 520 procedural and horse combinations.

### Automatic animal detail

The single source of target triangle counts is `res://scripts/mesh_budgets.json`. New animals inherit a profile from their shoulder height. Below 0.5 m uses small, below 1.2 m uses medium and larger animals use large. Bears, oxen and large cats may select large by anatomy. Birds select bird by type. Injuries use the living animal's profile. The horse uses imported Godot LODs.

The camera's projected bounding rectangle drives selection, including perspective FOV, orthographic size, zoom and viewport resolution. The four edges are 500, 270, 125 and 52 pixels. The 10% dead band prevents flicker. On mobile the highest procedural tier defaults to 1. Existing distance streaming and visibility gates still apply.

The procedural builder records the original cross sections and colors. A worker calculates vertex arrays at the requested density from those instructions. The main thread swaps meshes on the same animated parts and keeps the old mesh visible during a build. Each animal retains previously requested tiers until it leaves the world. One new job can start per frame. The targets are approximate because small eyes, claws and wing silhouettes retain minimum geometry. Scripted budgets do not modify combat or the server.

Run `godot --headless --script modules/foundry-west/test_detail.gd` from godot/next to verify the profiles, cache, injuries and camera zoom. Profile on physical devices before treating these defaults as frame-time guarantees.

### Coat detail in 1.22.0

Canids, cats and bears use cheek fans with variation by form and side. The timber wolf has irregular, curved collar strands. Both use the existing strand recipe and zoom policy. The shared coat shader filters cross-grain underfur and guard hairs independently using fragment derivatives. No additional texture reads are needed. Run test_species.gd and test_detail.gd for anatomy and tier regressions.

### Muscle response in 1.23.0

Wildlife uses lofted limb cross sections and a family-dependent abdominal tuck. The articulated leg meshes change thickness with joint bend independently of foot placement. The shared anatomy shader applies local rib, shoulder and hip deformation to the torso. Grazing stock uses its own feeding phase. The imported horse retains its 45-joint rig, animations and PBR textures with added surface detail and gait-driven deformation. Resident and travelling birds share keel geometry, wingbeat-driven breast expansion and feather relief. Infected appearances keep their injury geometry and restricted movement. These are visual effects only, with no gameplay or storage changes.

Run Godot 4.7 with a display from godot/next using
`godot --rendering-method gl_compatibility --resolution 640x360 --fixed-fps 30 --script modules/foundry-west/test_anatomy.gd`.
The render test freezes actor transforms and compares contraction extremes on all 40 wildlife species, 10 livestock types, 15 bird species and an infected wolf. Combine with test.gd, test_detail.gd, test_species.gd and test_injuries.gd. Physical device performance and species-by-species artistic review are separate checks.

### Maximum close-up detail in 1.24.0

At tier zero every animal, including birds, can use up to 50,000 triangles. Lower tiers retain their size-dependent budgets. A worker estimates exact costs for each primitive, increases contour resolution and skips collapsed triangles at the poles. Remaining capacity is spent on complete extra rings. The maximum applies when the subject fills the camera, including during desktop inspection. Mobile continues to start at tier one. Imported animals keep native Godot LODs. Test with test_detail.gd.

### Animal proportions and surface response in 1.25.0

Wildlife uses family-specific rib depth, flank taper, cranial scale and limb mass. The seven torso stations preserve the existing mesh refinement delta. Head attachments follow the same transform. The pasture builder aligns lower legs to their actual hooves and narrows the bridge from the poll to the muzzle. These edits affect rendered geometry only. The movement, contact solver and network data are unchanged.

Guard locks can inherit an outward normal from the pelt, including when the strand is mirrored. Fur direction curves at the shoulder. Rosettes open across the flanks and narrow into spots along the limbs. Pig skin uses fine pores, creases and sparse bristles. The imported horse keeps its original maps with adjusted normal response.

Resident wings layer flight feathers and shorter coverts over a reduced web. Each vane is one replayable recipe. At full detail it uses five curved sections and a raised shaft. Lower tiers remove the shaft and reduce sections. Distant overhead flocks keep their simpler geometry. The configured low-tier triangle counts are targets. The minimum topology of the feet, body and flight surfaces can exceed them.

Mill Pond passes its center and water height to the turf shader. Wet sand, grit and ripple relief fade into grass. Only the water mesh uses moving capillary normals and an approximate sky tint. There is no screen read or extra reflection pass. Timber uses latewood and checks, while stone bedding varies per block and ends at mortar.

Run test.gd for wing relief and basin alignment, test_detail.gd for all five tiers, and test_anatomy.gd under the Compatibility renderer for deformation. Inspect the pond near (-415, 4, -188) and compare wet and dry banks under a low sun. Check the shoulders on both sides of a moving wolf for reversed normals.

### Surface response in 1.26.0

The coat, plumage, horse and infected hide shaders distinguish dry fibres from moist surfaces. Timber and masonry use bounded relief at sharp joints. Grass, flowers, crop leaves and wheat vary roughness with veins and seed heads while reducing high-frequency contrast at distance. A wet bank reflects more strongly than the adjacent turf. Distant water highlights broaden and dim, while denser clouds transmit less light. These changes reuse the existing texture samples, geometry and material passes. No changes to timekeeping or simulation.

Review using the Compatibility renderer, with test.gd and test_anatomy.gd. Inspect dry fur and grass at grazing angles, and compare the highlights at the near and far banks of Mill Pond.

### Animal textures in 1.27.0

The coat shader uses the existing grain texture for the undercoat, tapered groups of guard hairs, fleece and sparse bristles. Animal meshes carry the groom direction in vertex colour alpha. The default 1 follows the back and 0.5 follows the legs. Keep the material opaque. Spot patterns use staggered rows. The horse retains its authored maps, white markings and dark points with a less saturated bay pigment. Infected animals keep their injury masks over a finer coat.

The plumage shader uses the same spare channel on bird meshes for a different purpose. A feather has 0 on the shaft and 0.9 at either edge. Web and body triangles use 1. Vertex colours interpolate across a vane so its barbs follow it as it folds. No mesh streams, textures or passes were added.

Run test.gd headlessly for the wing channels and test_anatomy.gd under the Compatibility renderer for leg tags and visible muscle response. Inspect the shoulder, hock, feather edges and horse socks at close and distant zoom.

### Farm profiles and texture selection in 1.28.0

Pig and sheep meshes have distinct body profiles, snouts, ears, tails, hocks and divided hooves. The pig rooting disc uses 0.85 vertex alpha for a moist finish. Wool crimp is restricted to cream fleece so the muzzle and legs retain short hair. The meshes use the same recipe system, feeding pivot and animal detail budgets.

The horse import hook stores the routes to its albedo, normal and packed ORM surfaces. Grass and the horse use the shared texture quality policy. Keep maps_1024, grass/maps_512 and res://scripts/texture_detail.gd when installing the module. See docs/TEXTURE-QUALITY.md for controls and testing.

### Coats and wings in 1.28.1

Coat grain groups hairs into locks and filters out fine ridges as they become smaller than a pixel. Sheep have more defined fleece curls. The horse mirrors its fine normal layer inside the padded hair quadrant of the atlas. Bird barbs curve along the wing with small breaks in the vane. These shader changes reuse the same texture samples and meshes.

Run test_textures.gd under each texture profile and test_anatomy.gd under Compatibility. Check a turning horse for seams, the sheep for short hair on the face, and a bird with its wings extended for the direction of the feather detail. Check the transition to distant views for shimmer.

### Surface detail in 1.28.2

Foundry West now supplies one 256 × 256 linear, mipmapped grain mask to the environment, plants, water, sky and animal materials, including the infected variants. This replaces two runtime noise bakes. The original broad pattern carries roads and weather. A second band adds small chips and pores with a local mean removed so distant surfaces stay quiet. The trunk uses a smaller warp to follow vertical fibres and the canopy and trunk reuse the existing fleck sample. Timber, paving, brick, tiles, plaster, corroded metal, glass, sand, furrows, grass, crops, pond ripples and cloud wisps use the existing passes and material slots.

Keep grain.png and its import settings together. The mask contains data, so use a linear single channel and a complete mip chain. From the repository root, regenerate it with Godot 4.7.2 using `godot --headless --path godot/next --script "$PWD/tools/bake_grain.gd"`. Run `sh tools/import_project.sh` and the tests in [texture quality](../../../docs/TEXTURE-QUALITY.md). Inspect foliage against the sky and mortar, bark and timber at oblique angles. Check the shoreline and field transitions in motion on the target phone.


### Creature silhouettes in 1.29.0

The same visual recipes drive the healthy and infected animal bodies. The
nine procedural stock models use different barrel depths, shoulder heights,
hocks and feet. The sheep has a quieter dorsal contour, a dark face and
limbs, cream staples with fine crimp, and separated hoof halves. The bay
horse uses a lower contrast brushed coat. The nine wildlife families share
the existing limb pivots but have separate withers, muzzle lengths, cheek
widths and abdominal profiles. The 15 birds use tapered keel sections,
different breast depths and swept wrists. Infected eyes reflect incident
light. No new shader samplers, material passes or runtime modules are required.

Run the scripts test_species.gd, test_detail.gd, test_injuries.gd and
test.gd with Godot in the client directory. Run test_anatomy.gd with a
display and the Compatibility renderer. Inspect a grazing sheep, the
front legs at the contact pose, swimming birds and a predator at 2, 5
and 9 metres. These are revisions to the current procedural meshes.
An all-quad source retopology, full locomotion and slope IK review and
sustained physical device profiling remain separate acceptance checks.

For the 45-joint mobile horse rebuild, extract BayHorse.glb and RustHound.glb
from f677563 into a separate source directory. Run python3 tools/mobile_skins.py
with that directory as its argument. Mane weights follow the parent neck.
Tail tips follow the second tail control. Import both outputs again before testing.
