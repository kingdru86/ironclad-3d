# Ironclad 3D — active owner directive

## Repository and completion rules

Develop the independent Godot 4 client and dedicated server in the private
`kingdru86/ironclad-3d` repository, branch `development`. `main` is the reviewed
baseline. Do not merge or deploy production without approval. Preserve existing
work and approved art/UI. Implement verified milestones and document unfinished
work honestly; a screen, parser pass or HTTP response does not establish completion.

Every optional feature must be an installable, versioned module with manifests,
dependencies, configuration, client/server entrypoints, migrations, assets, UI
registration, permissions, tests and documentation as applicable. Keep core
playable without optional modules. Provide reusable core contracts, lifecycle,
events, plugin registry, UI extension slots, persistence and transport. Enable,
disable and remove modules safely at a restart boundary, preserving owned data.

Server validates identity, movement, combat outcomes, loot, currency and items.
Clients never hold database credentials or authoritative privileges. The intended
persistent database is MySQL. Keep the client and server independently runnable,
with Docker Linux/Proxmox hosting, Windows/Android builds and future iOS support.

## Application and accounts

Flow: Title → Login/Register → Social Home → Game Selection → Server Selection →
Character Selection → World. Allow configured direct character selection.
Implement secure password hashing, sessions, recovery, remembered username,
secure device tokens and real biometric integration. Public player IDs use
`xxx-xxxx`; reconcile the approved sequential 101-block allocation with older
nonrepeating-digit requirements before changing the existing implementation.
Staff levels: 40 Administrator, 30 Moderator, 20 Staff, 10 Player; 35/25/15 reserved.
Support configurable granular permissions and audited administrative changes.

## Social-first development order

1. Complete secure accounts and persistent server storage, recovery and devices.
2. Complete server permissions; never trust user_level supplied by a client.
3. Finish editable profiles, pictures/covers and server-enforced privacy.
4. Friends: mutual accepted requests, refusal, cancellation, removal, blocking,
   and actual online/offline/in-game presence restricted to registered games.
5. Independent Yahoo-style messenger: real-time private/group conversations,
   persistent history, offline delivery, typing indicators and read receipts.
6. Persistent public/friends posts, comments/replies, reactions/sharing, image
   attachments, editing/deletion/reporting and permission checks.
7. Notification center, Character Showcase with all three owner-approved display
   modes, groups, community events, game library and collections. Recover the
   three exact Showcase modes from approved design before inventing substitutes.
8. Independent headers, dynamic/animated headers and consistent themes.
9. Admin dashboard, search, user management, custom ranks, moderation and audit.
10. Test Windows↔Android communication, privacy, permissions and restart persistence.

Preserve the approved responsive three-column Community Hub across every route:
identity/navigation left, page/feed center, friends/games right. Display clickable
ID below username. Games shelf contains only games the player added. Preserve all
15 themes and all 12 supplied Zodiac images, icons, gemstones and nameplates.
Do not regenerate the supplied artwork, stretch it or crop out its nameplates.

## World and game

Third-person stylized 3D survival PvPvE MMORPG with character PvP as primary
competitive focus. Keep integrated graphics and mobile support: scalable textures,
foliage, view distance, particles, lighting, shadows and resolution. Use the
[mobile technical art standard](TECHNICAL-ART.md) for all 3D asset, rig,
material, architecture and animation work. One unit equals one metre. Use
1.60–1.80 m human references with a 1.80 m maximum unless the owner specifies
otherwise. Use 2.44–3.05 m ceilings, 0.91 × 2.03 m doors and 0.91–1.22 m
hallways. Keep the player at human scale when checking clearance.

Sharktooth Island: 3500×3500m, 7×7 sectors of 500m; active streaming radius 3×3.
Foundry City is the central 400×400m safe starting city. Preserve all 49 sector
definitions, settlements, farms, class guildhalls, wilderness outposts, dungeons,
landmarks and hostile territories. Finish Foundry plus one adjacent wilderness
sector as the first playable slice. Terrain/environment generation and enemy
generation are independently configurable. Preserve Seasonal, Blitz and Eternal
worlds; Hardcore/graveyard Hall of Fame is planned, not implicitly implemented.

Core systems include lifecycle, authoritative transport, identity, entities,
movement/collision/navigation, world/sector management, combat/resources,
inventory/equipment contracts, persistence, events, registry, logging/config and
permissions. Enemies/NPCs are reusable definitions with patrol/aggression/chase,
abilities, respawn, loot, merchants, trainers, quests and dialogue. Enemy species
must be replaceable; use original or properly licensed assets.

Preserve established classes: Warrior, Trojan (dual one-handed weapons), Archer,
Mage, Paladin, Assassin, plus the remaining approved classes after reconciling the
original master designs. Class definitions provide stat growth, restrictions,
proficiencies, active/passive abilities, resources, animations, advancement,
trainers and quests. Use reusable data-driven ability/content interfaces.

Character XP and profession XP are separate. Make progression challenging and
configurable, with worthwhile resource/gear unlocks and player trade. Recover
original rebirth rules before implementing changes. Preserve future achievements,
titles, alignment, hidden classes, ascension and realms. Optional professions:
mining, woodcutting, fishing, farming, smithing, crafting, alchemy and cooking.
Economy includes shops, currency, IXC integration, trading and marketplace with
transactional duplication protection; no optional economy dependency in core.

Responsive combat: basic/ability melee, ranged and magic attacks, targets,
cooldowns, crit/accuracy/evasion, defenses/elements, effects, damage feedback,
animation synchronization, death/respawn and loot. PvP modules cover duels,
safe/open zones, ranked arenas, guild wars, territory and tournaments. Battle Pets
are an independent capture/collection/training/evolution/trade/battle module with
separate rankings and tournaments; never mandatory for primary character PvP.

Use proper humanoid rigs and idle/walk/run/attack/cast/hit/death animations,
distinct class silhouettes, visible equipment, appearance customization and
attachment contracts for future cosmetics, pets and mounts. Character selection
shows portrait/model, name/level/class, location/server, equipment and last played.
Creation supports name/class/appearance and starter/endgame visual previews;
preview equipment grants no items.

Preserve Conquer-inspired gameplay HUD: portrait/name with level/class below at
top left; minimap/location/coordinates/clock/connection top right; integrated
HP/resource orbs, centered action bar, XP, chat and module-registered menus along
the bottom. Keep desktop/mobile layouts readable and prevent overlapping controls.

First real loop: register/login, choose game/server/class/character, enter Foundry,
NPC starter quest, wilderness monsters, abilities, XP/loot/level/attributes/equipment,
return to sell/buy/complete quest/train, optional player challenge, logout and
reconnect with legitimate progress preserved.

Test modules independently and together, optional modules absent, data persistence,
reconnect/synchronization, malformed/malicious requests, missing dependencies,
install/removal, desktop/mobile layout and cross-device clients. Never claim a
feature complete solely from UI construction or unexecuted tests.
