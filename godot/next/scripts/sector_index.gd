class_name SectorIndex
extends RefCounted
## The world's grid of named sectors and landmarks, and which chunks are active near the player.

const GRID_SIZE := 7
const CHUNK_SIZE_M := 500.0
const ACTIVE_RADIUS := 1 # 3x3 chunks around the player

# One data record per 500m sector. Environment and enemy generators consume
# this index independently, so streaming never decides gameplay population.
const SECTORS := {
	"sector_0_6": {"x":0,"z":6,"region":"volcanic_islands","landmarks":["Caldera Magma Core","Pyrocore Forge","Ignis"],"dungeon":true},
	"sector_1_6": {"x":1,"z":6,"region":"sea_channel","landmarks":["Boat Transit","Deep Fishing"],"dungeon":false},
	"sector_2_6": {"x":2,"z":6,"region":"blightwood_village","landmarks":["5 Stilt Homes","Lifeforge Bio-Dome"],"dungeon":false},
	"sector_3_6": {"x":3,"z":6,"region":"dark_forest","landmarks":["Dark Forest Citadel","Arch-Lich Malakor","Phantom Hollow","Ritual Gate 5"],"dungeon":true},
	"sector_4_6": {"x":4,"z":6,"region":"dark_forest_rim","landmarks":["Blight Colossus Patrol","Wilderness Cabin"],"dungeon":false},
	"sector_5_6": {"x":5,"z":6,"region":"northeast_cliffs","landmarks":["Ancient Woodcutting Trees","Wilderness Cabin"],"dungeon":false},
	"sector_6_6": {"x":6,"z":6,"region":"northeast_ocean","landmarks":["Reef Rocks"],"dungeon":false},
	"sector_0_5": {"x":0,"z":5,"region":"volcanic_shore","landmarks":["Basalt Bunkers","Caldera Gate"],"dungeon":false},
	"sector_1_5": {"x":1,"z":5,"region":"sunforest_coast","landmarks":["Sunforest Raider Camp"],"dungeon":false},
	"sector_2_5": {"x":2,"z":5,"region":"desert_border","landmarks":["Forgotten Bandits Stash","One-Eyed Vane"],"dungeon":true},
	"sector_3_5": {"x":3,"z":5,"region":"sunken_ruins","landmarks":["Sunken Ruins Outpost","Sunken Catacombs","Specter Crypt"],"dungeon":true},
	"sector_4_5": {"x":4,"z":5,"region":"river_gorge","landmarks":["Overgrown Conservatory Vault","Spore-Weaver Matriarch"],"dungeon":true},
	"sector_5_5": {"x":5,"z":5,"region":"snowy_ridge","landmarks":["Hunter Tracking Zone","Frostwing Wyvern"],"dungeon":false},
	"sector_6_5": {"x":6,"z":5,"region":"glacier_mines","landmarks":["Glacier Cavern","Drakon Wyrmscale Aerie"],"dungeon":true},
	"sector_0_4": {"x":0,"z":4,"region":"west_coast","landmarks":["Fishing Coast","Wilderness Cabin"],"dungeon":false},
	"sector_1_4": {"x":1,"z":4,"region":"sunforest","landmarks":["Timberwatch Hold","Water Sawmill","Sunforest Menhir Gate"],"dungeon":false},
	"sector_2_4": {"x":2,"z":4,"region":"hardwood_desert","landmarks":["Dustbowl Oasis","Aegis Bulwark Well","Dustbowl Obelisk"],"dungeon":false},
	"sector_3_4": {"x":3,"z":4,"region":"hardwood_desert","landmarks":["Scorpions Gulch","Krag the Iron-Hand"],"dungeon":true},
	"sector_4_4": {"x":4,"z":4,"region":"hardwood_desert","landmarks":["Ironclaw Stronghold","Red Mesa Quarry","Ravager Pit"],"dungeon":true},
	"sector_5_4": {"x":5,"z":4,"region":"frostpeak","landmarks":["Frostpeak Village","Alpine Ridge Gate"],"dungeon":false},
	"sector_6_4": {"x":6,"z":4,"region":"snowy_cliffs","landmarks":["Mithril and Adamantite Veins"],"dungeon":false},
	"sector_0_3": {"x":0,"z":3,"region":"western_cliffs","landmarks":["Windmills","Wilderness Cabin"],"dungeon":false},
	"sector_1_3": {"x":1,"z":3,"region":"farmland","landmarks":["Millbrook Haven","Grain Mill","Whispering Root Barrow"],"dungeon":true},
	"sector_2_3": {"x":2,"z":3,"region":"farmland","landmarks":["Old Mill Cellar","Fertile Crop Fields"],"dungeon":true},
	"sector_3_3": {"x":3,"z":3,"region":"foundry_city","landmarks":["Foundry City","Hearthstone Inn","Shrine of Dawn"],"safe":true},
	"sector_4_3": {"x":4,"z":3,"region":"river_valley","landmarks":["Foundry East Road","River Bridge","Wilderness Cabin"],"dungeon":false},
	"sector_5_3": {"x":5,"z":3,"region":"alpine_hunter_rest","landmarks":["Hunter Rest","Juggernaut Gatehouse","Frostbite Wolf Den"],"dungeon":true},
	"sector_6_3": {"x":6,"z":3,"region":"east_shore","landmarks":["Icy Coves","Deep Fishing"],"dungeon":false},
	"sector_0_2": {"x":0,"z":2,"region":"southwest_sea","landmarks":["Kelp Beds"],"dungeon":false},
	"sector_1_2": {"x":1,"z":2,"region":"driftwood_pier","landmarks":["Driftwood Pier","Fishmonger","Boatwright"],"dungeon":false},
	"sector_2_2": {"x":2,"z":2,"region":"orchard_farm","landmarks":["Western Orchard Farm","Claimable Homestead","Beehives"],"dungeon":false},
	"sector_3_2": {"x":3,"z":2,"region":"harborport","landmarks":["Harborport","Ferry NPCs","Foundry Ley-Gate"],"safe":true},
	"sector_4_2": {"x":4,"z":2,"region":"east_farm","landmarks":["East Valley Farm","Silo","Husbandry Pastures"],"dungeon":false},
	"sector_5_2": {"x":5,"z":2,"region":"raider_fort","landmarks":["Avalanche Watch Fort","Conquerable Guild Base"],"dungeon":false},
	"sector_6_2": {"x":6,"z":2,"region":"southeast_peninsula","landmarks":["Coastal Cliffs","Wilderness Cabin"],"dungeon":false},
	"sector_0_1": {"x":0,"z":1,"region":"southwest_ocean","landmarks":[],"dungeon":false},
	"sector_1_1": {"x":1,"z":1,"region":"sharktooth_town","landmarks":["Sharktooth Town","8 Claimable Homes","Barnacle Grotto"],"dungeon":true},
	"sector_2_1": {"x":2,"z":1,"region":"southern_bay","landmarks":["Smugglers Sea Caves","Captain Vane"],"dungeon":true},
	"sector_3_1": {"x":3,"z":1,"region":"harbor_channel","landmarks":["Boat Lanes","Spire Transit"],"dungeon":false},
	"sector_4_1": {"x":4,"z":1,"region":"bristle_reef","landmarks":["Sunken Galleon Hold","Drowned First Mate"],"dungeon":true},
	"sector_5_1": {"x":5,"z":1,"region":"southeast_bay","landmarks":["Shallow Reefs","Fishing Hotspots"],"dungeon":false},
	"sector_6_1": {"x":6,"z":1,"region":"southeast_ocean","landmarks":[],"dungeon":false},
	"sector_0_0": {"x":0,"z":0,"region":"southwest_ocean_origin","landmarks":[],"dungeon":false},
	"sector_1_0": {"x":1,"z":0,"region":"vermillion_atoll","landmarks":["Vermillion Atoll","3 Beach Shacks","Deep Sea Fishing"],"dungeon":false},
	"sector_2_0": {"x":2,"z":0,"region":"south_archipelago","landmarks":["Rock Stacks","Kraken Spawn"],"dungeon":false},
	"sector_3_0": {"x":3,"z":0,"region":"the_spire","landmarks":["The Spire","Arcane Warden","Voltstriker Relay","Grand Nexus"],"dungeon":true},
	"sector_4_0": {"x":4,"z":0,"region":"south_central_ocean","landmarks":[],"dungeon":false},
	"sector_5_0": {"x":5,"z":0,"region":"bristle_cove","landmarks":["Bristle Cove","4 Cottages","Zephyr Lighthouse"],"dungeon":false},
	"sector_6_0": {"x":6,"z":0,"region":"southeast_ocean_corner","landmarks":[],"dungeon":false}
}

static func id_at(x: int, z: int) -> String:
	return "sector_%d_%d" % [clampi(x,0,GRID_SIZE-1),clampi(z,0,GRID_SIZE-1)]
