# Ironclad: New World

A third-person, stylized 3D **survival PvPvE MMORPG** built in Godot 4. Players start in
**Foundry City**, a safe walled settlement on **Sharktooth Island**, pick one of six classes
and push out into a wilderness that gets more dangerous the farther they go, for loot,
levels and randomly rolled gear. Monsters and other players can attack at the same time, and
character PvP is the main competitive focus.

Every character is made for one **game version**: **Eternal** (permanent), **Seasonal**
(90-day seasons with a new island layout each time) or **Blitz** (45-day rounds, half a season, at 4x the rates). When a
season or round ends, its characters carry everything into Eternal. Around the game sit
**guilds**, friends, a messenger with chat rooms, profiles and notifications, all in the same
gothic iron style as the HUD.

It plays on **Windows and Android**, solo (an offline world that runs on the device) or
online against a dedicated, server-authoritative Godot server, in a medieval-fantasy
setting. Every feature is a plug-and-play module, so systems such as Battle Pets,
professions and PvP modes can be added or switched off without touching the core.

> **Status:** early development. Foundry City, combat, loot and gear, characters, guilds,
> game versions and the island map work end to end; the wider world (camps, dungeons,
> professions, trading) is still ahead. See [What's next](#whats-next).

---

## What works today

### Play and accounts
- **Title screen → Single Player or Multiplayer.** Single Player starts a private world on
  the device with no sign-in. Multiplayer connects to the game's server by itself; players
  only sign in or register (no server address to type), then go straight to their characters.
- **Accounts:** registration, sign-in, hashed passwords, sessions, remembered username and
  device, recovery codes, staff levels and audited permissions.
- **Characters:** up to **5 per account**, created with a name, class and **game version**,
  picked on a character select screen (picking plays at once), and deleted after typing the
  name to confirm. New characters always start fresh, even with a reused name.
- **Game versions** (chosen at creation, locked to the character):
  **Eternal** (permanent progression), **Seasonal** (90-day seasons; the island gets new map
  layouts each season) and **Blitz** (45-day rounds, half a Seasonal season, with 4x Seasonal's XP and gear drops). When a
  season or round ends, its characters move to Eternal with everything they earned. The HUD
  shows the current round and time left.
- **Shared world:** players see each other move in real time over UDP (DTLS-encrypted when
  the server enables it), and the server corrects positions and saves where you left off.
- **Sharktooth Island:** 7 x 7 maps of 500 m around Foundry City, streamed 3 x 3 around you
  as you walk. The outer maps are generated from the season's seed (the same for everyone, new
  each season) and follow each region: farmland, forests, desert dunes, snowy and volcanic
  mountains, and the sea at the coast. Danger rises from Foundry outwards: Safe, Outskirts,
  Wilds, Deep wilds.
- **In-app updates:** the client finds, downloads (with progress) and applies new content
  packs from GitHub releases.

### Appearance
- Pick a **body** (male or female), **skin tone** and **hair color** when creating a character,
  separate from class, and change them later in MENU > LOOK.
- **What you wear is what everyone sees:** each armor piece shows on the body, trim takes the
  color of the item's rarity, capes swing as you move, and each hand shows its own weapon.
  Pieces with no model yet show the plain body.

### Classes and combat
- **Six classes:** Warrior, Trojan, Archer, Sorcerer (fire and elemental), Paladin and
  Cleric (water healer), each with its own stats, attribute profile and passive.
- **Server-authoritative combat:** targeting, auto-attack, three skills with cooldowns,
  crits, dodge, armour and resistance, elemental damage, shields, energy, status effects
  (burning, chilled, shocked, poisoned and more), thorns, monster tiers up to world bosses,
  death and respawn, XP and levels, four attributes and rebirth.
- **Monsters:** Scrap Raiders, Rust Hounds and Carrion around Foundry, with tiered
  elites and bosses.

### Items and gear
- **Bag and gold**, potions, and **randomly rolled drops**: rarities from Common to Mythic,
  rolled affixes, item levels and Battle Power, with drops leaning toward the killer's class.
- **14 weapon types.** One-handed weapons (sword, axe, mace, dagger, rapier, claws, wand)
  deal 1× damage; two-handed weapons (greatsword, greataxe, warhammer, glaive, longbow,
  crossbow, staff) deal 2×. Any class may use any weapon except **bows, crossbows and
  quivers, which are Archer-only**. Trojans dual wield.
- **Off-hand slot:** shield, orb, tome or quiver. A two-handed weapon frees the off-hand,
  except that a bow or crossbow keeps its quiver.
- **Eleven equipment slots** (capes have their own) whose gear adds to your combat stats, with icons and the
  equipped weapon shown in the character's hand.
- **Ground loot** with a short owner window, and a **death bag**: when you die, your bag
  and worn gear stay where you fell for 45 minutes; you keep your gold.
- **City recovery shelf and treasury** (MENU > CITY): what is left in a death bag after 45
  minutes goes to the city. For 24 hours only its owner can buy it back, then anyone can buy
  it for 7 days, and what nobody buys is sold to traders. All of that gold funds the city
  treasury.

### Interface
- **Static title and menu art**, then a gothic iron **sign-in** and **character** screens.
- **Gothic iron HUD:** a centred hotbar with life and mana orbs at its ends, a top-left
  plate (portrait, level, Power, name, class, effects), minimap, party list, chat feed and
  a MENU (Character, Bag, Skills, Social, System; Esc opens it too). SOCIAL opens Profile,
  Messenger, Friends and Guild; SYSTEM opens Settings and Alerts. No floating buttons.
- **Character sheet** (stats, attributes, equipment) and **bag** panels in the same iron
  style as the title, sign-in and character screens.
- **Place and danger** of the map you are on (for example *Foundry City — Safe*) under the
  top-right corner, and for Seasonal and Blitz characters the round and time left
  (for example *ROUND 1 • 13d left • XP x3 • DROPS x2*).
- **Touch controls** for phones; keyboard and mouse on PC.

### Guilds
- Characters found or join a **guild** in their own game version, with leader, officer and
  member ranks, invites (also sent as notifications), a guild notice, a live roster with who is
  online, and **guild chat** (also shown in the HUD chat).

### Community Hub
- Opened from SOCIAL in game, in the same framed iron style, with **RETURN TO GAME** and ✕.
- **Player identity** on the left: banner, framed portrait, name and User ID, worn title and
  earned badges, presence, guild with crest and rank, the last played character, and a
  **Character Showcase** with a turning 3D preview and the equipped gear. Players choose who may
  see their character, guild, equipment and what they are playing.
- Profiles with avatars, pictures and covers, privacy settings, friends and presence
  (online, away, busy, invisible, and in game with the character and world), a **messenger** with a buddy list and chat rooms, and
  **notifications** (ALERTS, with the unread count).
- An **activity feed** for posts, comments, reactions and shares, plus the game milestones
  players choose to share, kind by kind: levels, rebirths, guilds and rare finds (with the
  item's artwork in its rarity colour). Each kind has its own card; portraits and names open
  profiles; posts can be Friends, Public or Only me; staff can pin official announcements.
- **Parties** of up to four friends: invite or join from a friend's menu, and see the party in
  the game's HUD.
- A community rail with player search, friend requests, upcoming events, server status and
  maintenance notices, friends' new badges and the week's highlights.
- A community Home topped by the zodiac banner of your choice, a header with unread counts, an account menu
  (profile, privacy, status, sign out) and one search box for players, guilds, groups and events.

### Under the hood
- **Plug-and-play modules:** every feature is a versioned module with a manifest, README
  and tests that talks to others only through contracts. Optional modules can be switched
  off without breaking the game, and the server checks every action.
- **Automated tests** for the client, the server and module independence run on every pull
  request.

---

## What's next

**World**
- Hand-built maps for the 8 around Foundry City (they use a fixed generated layout for now),
  and the island's settlements, farms, class guildhalls, outposts, dungeons and landmarks.
- Spawns and loot that follow each map's danger tier, and a staff command to start a season.
- Wilderness camps, commanders and hunters.
- A Hardcore version (one life, with a graveyard Hall of Fame).

**Game loop**
- NPCs, a starter quest, merchants and trainers (buy, sell and train in Foundry).
- More class and weapon skills, appearance customization, mounts, and achievements and
  titles.
- Professions (mining, woodcutting, fishing, farming, smithing, crafting, alchemy, cooking).
- Economy: shops, player trading and a player marketplace, and the treasury paying for guards,
  repairs and events.
- PvP modes: duels, open zones, ranked arenas, guild wars, territory and tournaments.
- Guild halls and a guild bank; Battle Pets as an optional module.

**Items and art**
- Icons and 3D models for every weapon type and off-hand item (only the sword model exists
  so far), and other players seeing your held weapon.
- Attack Speed, Cooldown Reduction and Movement Speed affixes taking effect.
- Optional iron frames for panels and item cells, a title logo, and a smaller zodiac
  banner for the community pages.

**Community and platform**
- Character Showcase, groups and events pages in the iron style.
- Scalable database storage, HTTPS for public servers, real biometric unlock, and full
  Windows ↔ Android testing.

---

## Repository

| Folder | What's in it |
|---|---|
| `godot/next` | The 3D client: core, modules (`modules/`), screens, Windows and Android export settings |
| `godot/server` | The dedicated server: accounts API, game modules, storage, migrations |
| `godot/shared`, `godot/plugins` | Shared contracts (`modkit`) and reusable plugins |
| `docs` | The owner's development directive (`MASTER-DEVELOPMENT.md`), module architecture and design references |
| `tools` | Verification, module checks, content-pack and local-world builders |

Development happens on feature branches merged into `main` after review.

## Running it

Use **Godot 4.7.2**. Clone with symlinks enabled: `godot/next/modkit` and
`godot/server/modkit` must point at `godot/shared/modkit`. On Windows, turn on Developer
Mode and clone with `git -c core.symlinks=true`.

```
python tools/verify_migration.py                      # full client and server test suite
python tools/build_localworld.py                      # pack the server for Single Player
sh godot/build.sh server
HTTP_PORT=8080 PORT=17400 godot --headless --path godot/build/server
godot --path godot/next                               # run the client
```

**Server address.** Multiplayer connects to the address in
`godot/next/config/server.json`, currently the host PC on the home network,
`http://192.168.0.13:8080`. Release builds replace it with the repository variable
`IRONCLAD_API_URL` when that is set. Phones must be on the same network as a LAN server.
Turn on HTTPS before opening a server to the internet.

## Deployment and releases

- **Database:** see `godot/server/storage/mysql/README.md`. Server and database secrets
  stay outside Git.
- **Docker:** `sh godot/build-server.sh` keeps the current image and one rollback image.
- **Releases:** the Android release workflow builds the content pack and a signed APK
  (when signing secrets are set) and publishes them as the `dev-latest` release, keeping
  one previous release. Installed clients update from there (`updates/README.md`).
- **Exports:** `godot/next/export_presets.cfg` has Windows and Android presets;
  `sh godot/android.sh` exports Android locally. Signing material never goes in Git.
