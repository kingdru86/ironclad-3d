class_name WorldConfig
extends RefCounted
## World measurements shared by the map and gameplay: world size, player size, interiors,
## doors and the safe city's footprint.

# Authoritative world scale for the 3D rebuild. All generators and placement
# tools should consume these values instead of inventing local measurements.
const WORLD_SIZE_M := Vector2(3500.0,3500.0)
const PLAYER_HEIGHT_M := 1.8
const PLAYER_CAPSULE_RADIUS_M := 0.38
const INTERIOR_CEILING_MIN_M := 3.5
const INTERIOR_CEILING_MAX_M := 4.0
const STANDARD_DOOR := Vector2(1.6,2.5)
const STANDARD_HALLWAY_M := 2.8
const SAFE_CITY_HALF_M := 32.0
const SAFE_CITY_FOOTPRINT_M := Vector2(64.0,64.0)
const SETTLEMENT_MIN_SPACING_M := 350.0
const SETTLEMENT_MAX_SPACING_M := 500.0
const STARTER_BUFFER_MIN_M := 800.0
const STARTER_BUFFER_MAX_M := 1000.0

# Physics layers shared by every world, player and camera script. Layer 1 is
# static world geometry; layer 2 is the player. Add new layers here, not locally.
const PHYSICS_LAYER_WORLD := 1
const PHYSICS_LAYER_PLAYER := 2

# Default third-person movement tuning, in metres and seconds.
const PLAYER_WALK_SPEED_MPS := 4.0
const PLAYER_SPRINT_SPEED_MPS := 7.0
const PLAYER_JUMP_SPEED_MPS := 5.5
const PLAYER_GRAVITY_SCALE := 1.5

const SETTLEMENTS := {
	"safe_city": {"count":1,"footprint":Vector2(280,280),"buildings":Vector2i(45,55),"claimable":false},
	"frontier_city": {"count":2,"footprint":Vector2(250,250),"buildings":Vector2i(20,25),"claimable":true},
	"zombie_town": {"count":2,"footprint":Vector2(250,250),"buildings":Vector2i(20,25),"claimable":true},
	"raider_stronghold": {"count":2,"footprint":Vector2(150,150),"buildings":Vector2i(8,12),"claimable":true},
	"abandoned_village": {"count":4,"footprint":Vector2(140,140),"buildings":Vector2i(6,10),"claimable":true},
	"abandoned_farm": {"count":5,"footprint":Vector2(100,100),"buildings":Vector2i(3,4),"claimable":true},
	"mine_quarry": {"count":3,"footprint":Vector2(80,80),"buildings":Vector2i(3,4),"claimable":true},
	"wilderness_outpost": {"count":10,"footprint":Vector2(20,20),"buildings":Vector2i(1,2),"claimable":true}
}

const BUILDING_DIMENSIONS := {
	"cabin": Vector3(6,4,8),
	"farmhouse": Vector3(12,7.5,15),
	"apartment": Vector3(16,11,22),
	"manor": Vector3(20,9,26),
	"blacksmith": Vector3(14,6,18),
	"lumber_mill": Vector3(16,6.5,24),
	"tannery": Vector3(12,4.5,14),
	"clinic": Vector3(10,4.5,12),
	"barn_silo": Vector3(18,9,28),
	"smokehouse": Vector3(12,5,16),
	"watchtower": Vector3(5,10,5),
	"armory": Vector3(18,8,24),
	"hospital_lab": Vector3(24,11,32),
	"church_hall": Vector3(20,14,32),
	"gatehouse": Vector3(12,9,10)
}

# Guild names and class membership are content data. Designers can rename a
# class or move it between halls without changing the world generator.
const CLASS_GUILDHALLS := [
	{"id":"martial_barracks","name":"Grand Martial Barracks","classes":["Warrior","Knight","Berserker"],"size":Vector3(24,9,32),"features":["arena","weapon_racks","training_dummies"]},
	{"id":"ranger_lodge","name":"Ranger and Scout Lodge","classes":["Ranger","Hunter"],"size":Vector3(16,7,22),"features":["archery_range","map_table","kennel"]},
	{"id":"arcane_spire","name":"Arcane Spire","classes":["Mage","Warlock","Summoner"],"size":Vector3(20,16,20),"features":["summoning_circle","library","enchantment_altar"]},
	{"id":"sanctuary","name":"Sanctuary of Light","classes":["Cleric","Paladin"],"size":Vector3(22,14,34),"features":["healing_fountain","relic_vault","bell_tower"]},
	{"id":"shadow_den","name":"Shadow Den","classes":["Rogue","Assassin"],"size":Vector3(14,6,18),"features":["hidden_basement","lockpick_range","poison_lab"]},
	{"id":"tinkerer_guild","name":"Tinkerer and Alchemist Guild","classes":["Engineer","Alchemist"],"size":Vector3(18,8,24),"features":["gadget_bench","trap_bay","potion_stills"]}
]

const WILDERNESS_CLASS_OUTPOSTS := [
	{"class":"Warrior","landmark":"Ruined Colosseum","size":Vector2(25,25),"biome":"raider_frontier"},
	{"class":"Knight","landmark":"Warlord Camp","size":Vector2(25,25),"biome":"raider_frontier"},
	{"class":"Berserker","landmark":"Broken Arena","size":Vector2(25,25),"biome":"quarry"},
	{"class":"Ranger","landmark":"Hunting Treehouse","size":Vector2(10,12),"biome":"dark_forest"},
	{"class":"Hunter","landmark":"Tracker Blind","size":Vector2(10,12),"biome":"dark_forest"},
	{"class":"Mage","landmark":"Abandoned Observatory","size":Vector2(14,14),"biome":"zombie_town"},
	{"class":"Warlock","landmark":"Corrupted Ruin","size":Vector2(14,14),"biome":"zombie_town"},
	{"class":"Summoner","landmark":"Veiled Conclave","size":Vector2(14,14),"biome":"hardwood_desert"},
	{"class":"Cleric","landmark":"Roadside Abbey","size":Vector2(12,18),"biome":"crossroads"},
	{"class":"Paladin","landmark":"Ruined Shrine","size":Vector2(12,18),"biome":"crossroads"},
	{"class":"Rogue","landmark":"Smuggler Cove","size":Vector2(12,16),"biome":"abandoned_town"},
	{"class":"Assassin","landmark":"Sewer Hideout","size":Vector2(12,16),"biome":"abandoned_town"}
]
