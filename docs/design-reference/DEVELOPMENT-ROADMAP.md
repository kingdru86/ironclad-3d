# IRONCLAD development agreement

## CURRENT DEVELOPMENT PRIORITY — FOUNDATION CORRECTION (2026-11-06)

**P0: Complete and reconcile classes, level progression, attributes, items, equipment and their persisted combat effects BEFORE expanding the game.** This supersedes the earlier instruction to make login/session Phase 1 the active first task; keep remaining session regressions tracked, but do not start new PvP, guild, economy, bosses, world expansion, or visual redesign while this foundation is inconsistent.

Implementation order:
1. **Audit the existing source and saved data.** Preserve viable art and behavior, while treating frame artwork separately from the playable class identity.
2. **Fix class creation and progression.** Restore the twelve original equipment classes in character creation and retain compatibility with the five newer class IDs on existing characters. Verify each class's starter gear, main stat, Garage display, and combat technique.
3. **Apply the latest agreed leveling rules:** level cap **70** and rebirth cap **3**. New characters start from the verified base attributes and earn progression through the existing server-owned XP/rebirth engine. Do not silently restore older 140/5 values.
4. **Implement the four existing attributes consistently** in display, equipment preview, combat and persistence: Strength, Intelligence, Willpower and Dexterity. Keep current verified formulas as the source of truth; proposed carry-capacity, mana, Vitality and regeneration rules remain unapproved until explicitly reconciled. Ensure earned/spent/unspent points cannot be duplicated by respec, rebirth, refresh, or API calls.
5. **Repair item generation, slots, equipping and stat calculations.** Retain all confirmed rules in ITEM-SYSTEM.md (rarity BP, GAs, sockets/gems, enhancement, Mythic origins/cap, set BP, item cards and workshop safeguards); finish per-class slot/weapon eligibility and usable item pools. Preserve the existing Diablo-style affix direction, server-authoritative inventory and equipment state, actual equipped-item stat application, preview-versus-equipped parity, the item detail/hover UI and equipment BP breakdown. Do not fabricate unrecovered drop rates, roll caps, GA tiers or workshop odds: explicitly gate features until their tables are approved.
6. **Migrate and verify existing characters and items.** Include all current level-1 characters, keep existing legitimate equipment and progression, validate character- and server-specific saves, test the live-like migration on fixtures, then verify persistence, inventory capacity, loadouts, class restrictions, and PvE combat results.

**P0 completion gate:** character creation and every class work end-to-end; valid level-1 characters have correct stats/gear; level-up and reborn are bounded and grant correct points; equipped items change real combat stats and carry capacity; item generation/equip/unequip/preview and set/BP/GA calculations are consistent; legacy saves migrate without losing items; desktop/mobile inventory cards work; security tests, type checks and production build pass. Only then resume the next game expansion. Mark boxes complete only after tests actually pass.


User checklist received October 25, 2026. Latest instruction: continue without requesting approval between tasks. Work through the checklist incrementally, audit existing functionality before changing it, and verify each completed feature. Preserve the approved design and leave undecided numeric balance rules pending.

## Phase 1 — Garage & Character Panel

Requested layout refinement: garage contains the centered character with side stats and inventory below. Item inspection opens on selection and uses a compact card (maximum 360px wide) with a close control. Explore links to independent bank, blacksmith, gemworks, shop, bounty, arena, build lab, appearance, power and match-history pages. These screens reuse the saved character and item controls; numeric rules remain unchanged. Browser checks cover destination navigation, Back/Forward, direct reload, phone layout, and a bank deposit/withdrawal round trip.

- [x] Diablo IV-inspired garage layout using the existing approved design

Layout correction: the combat stats and progression panels must remain beside the robot at every screen size. Phone and tablet views scale the three-column composition together instead of stacking sidebars underneath. Verified at 390px and 1024px.
- [x] Center robot with clickable equipment slots

Slot review: preserved the centered static robot and all ten slot positions. A native modal keeps equipment selection readable outside the scaled phone character sheet, with component thumbnails, rarity/BP, equipped labels, actual GA stars, keyboard dismissal and focus return. Slot inventory navigation filters to the selected equipment type. Verified a server-saved equipment swap and restoration, phone layout, Escape, and inventory navigation.
- [x] All currently implemented combat stats on the left, with expandable attributes and weapon details
- [x] Level, HP, MP, XP and XP to next level on the right
- [x] Total Battle Power and equipment BP breakdown
- [ ] Credits, currencies and resources
- [x] Inventory grid with equipment icons
- [ ] Filtering by rarity, type and slot
- [x] Sorting and search
- [x] Side-by-side equipment comparisons
- [x] Preview stat and BP changes before equipping
- [x] Robot naming and appearance customization
- [x] Robot color customization
- [x] Mobile garage navigation
- [ ] Clean, functional character panel and inventory

Character insight pass: the sheet uses live combat formulas, shows the full critical damage multiplier, and exposes attributes, weapon cadence/cost and selected programs. Right-side details sum equipped item BP plus level and full-set bonus. Saved sale credits and combat consumables are displayed; XP, next-level requirements and undefined resource balances stay pending. Compact current/preview tables calculate proposed equipment on a clone, including set thresholds and Crafted Mythic restrictions. Tests cover equivalence to an actual equip, unchanged original state, combined filters, name sorting and multiword search. Phone browser checks retain side panels beside the robot and bound the comparison list to 230px. Equipment type filtering now supports ranged weapons, close-quarters weapons, all weapons, and armor/components. Consumables and materials are still separate from the equipment backpack, so the overall item-type checklist remains open.

## Phase 2 — Equipment & Item Generation

Layout validation (October 25, 2026): retained the existing robot art and orange/cyan theme; refined rounded panels with combat stats left, equipment center, and progression/resources right. Moved character selection above the panels and grouped appearance controls below. Garage opens at the character overview instead of jumping to inventory. Verified desktop, 1024px tablet, and 390px phone widths without horizontal overflow, plus character switching, the equipment picker, and appearance disclosure.

- [x] Common +1 BP, Uncommon +2 BP, Rare +3 BP, Legendary +4 BP, Mythic +5 BP
- [x] Randomized equipment by type and rarity
- [x] Slot-eligible randomized affixes; at most five natural affixes
- [ ] Greater Affixes upgrade existing affixes; maximum five GAs per item
- [x] Each GA grants +2 BP and one filled purple star
- [x] Rarity-specific holographic frames
- [x] Preserve the approved equipment card template
- [x] Base damage or armor shown separately
- [x] Found and Crafted Mythic origins
- [x] Maximum two Crafted Mythics equipped; Found Mythics limited only by slots
- [ ] Equipment sets and set bonuses
- [ ] Unique abilities for eligible Legendary and Mythic items
- [ ] Complete equipment BP calculations with equipment BP maximum 255
- [x] Persist generated items and every property

## Phase 3 — Equipment Workshop

- [ ] Workshop interface
- [ ] Enhancement through +12; +1 BP per level
- [ ] Equipment Endowment
- [ ] Tempering; rare sixth affix obtainable only here
- [ ] Transmutation: maximum five stages, +10% all item stats per success
- [ ] Initial guaranteed Transmutation opportunity
- [ ] Progressively lower continuation chances
- [ ] Failure can permanently lock an item; display UNMODIFIABLE
- [ ] Maximum two sockets per item
- [ ] Red Offense Pearl, blue Defense Trillion, green Utility Rose gems
- [ ] Ten gem ranks; rank 10 grants 15 BP per gem
- [ ] Gem upgrade materials, socketing and removal
- [ ] Repair and durability
- [x] Salvage
- [ ] Upgrade costs and materials shown before action
- [ ] Success chances and risks shown before action

## Phase 4 — Robot Stats & Combat

- [ ] HP, MP and attack damage calculations
  - [x] Centralize and document the live starting attributes, component life/movement, weapon damage/cadence/projectile speed, armor, energy, critical, dodge, healing, Overpower and resistance contributions without changing saved balance
- [ ] Armor and defense
- [ ] Elemental and damage resistances
- [ ] Attack speed
- [ ] Critical chance and critical damage
- [ ] Dodge, block and damage reduction
- [ ] Active skills and passive abilities
- [ ] Skill cooldowns and MP/energy costs
- [ ] Status effects, buffs and debuffs
- [ ] Combat animations and damage indicators
- [ ] AI practice combat
- [ ] Combat logs and results
- [ ] Experience and reward distribution

**PARTIAL (code):** PvE matches now require a single-use server-issued encounter authorization tied to the selected world, character slot, encounter mode, difficulty, and enemy tier. Result submission validates authorization expiry, replay timing, character identity, and duplicate completion before saving match history. Browser combat simulation remains suitable for beta PvE but is not authoritative enough for ranked PvP; ranked outcomes still require server-owned simulation.

**COMPLETE (code):** authorized PvE results update a world- and character-specific combat record transactionally. The Arena displays encounters, wins/losses/draws, cumulative damage, fastest victory, and mastery kills for Regular, Elite, Enhanced, Boss, Uber, and World enemies. Training sessions do not alter the record.

## Phase 5 — PvP Arena

- [ ] 1v1 duels
- [ ] Ranked matchmaking
- [ ] Unranked friendly battles
- [ ] Opponent level and BP
- [ ] Seasonal rankings and leaderboards
- [ ] Wins and losses
- [ ] Match history and PvP rewards
- [ ] Seasonal achievements
- [ ] Replays and spectators
- [ ] Tournaments
- [ ] Server combat validation and anti-cheat

## Phase 6 — PvE Missions & AI

- [ ] AI enemy robots: normal, elite and bosses
- [ ] Mission selection and difficulty tiers
- [ ] XP progression and leveling
- [ ] Loot tables and randomized drops
- [ ] Salvage and resource missions
- [ ] Daily and weekly challenges
- [ ] Boss encounters
- [ ] Rare Legendary and Mythic drops
- [ ] PvE achievements and mission rewards

## Phase 7 — Economy & Crafting

- [ ] Define currencies, crafting materials and upgrade resources
- [ ] Vendor shops, purchases and sales
- [ ] Recipes and crafting
- [ ] Material storage and conversion
- [ ] Equipment dismantling
- [ ] Balance prices and upgrade costs
- [ ] Secure player trading
- [ ] Marketplace listings and purchase history
- [ ] Prevent duplication exploits

## Phase 8 — Multiplayer & Community

- [ ] Public profiles and robot showcases
- [ ] Friends and direct PvP challenges
- [ ] Guild creation, membership, rankings and rewards
- [ ] Guild and global tournaments
- [ ] Notifications and inbox
- [ ] Reporting and moderation

## Phase 9 — Database & Backend

- [ ] Persistent accounts and secure authentication
- [ ] Save builds, levels, stats and XP
- [ ] Save inventory, equipped items, rarity and affix rolls
- [ ] Save GAs, enhancement, Endowment and Transmutation
- [ ] Save locked status, sockets, gem types/ranks and durability
- [ ] Save materials, currencies and transactions
- [ ] Save PvP history/rankings and PvE progression/achievements
- [ ] Validate equipment changes and Battle Power on the server
- [ ] Prevent duplication and currency exploits
- [ ] Database transactions
- [ ] Automated backups and tested restores
- [ ] Admin tools, error logging and performance monitoring

## Phase 10 — UI, Polish & Release

- [ ] Desktop and mobile garage responsiveness
- [ ] Tooltips and stat comparison indicators
- [ ] Rarity animations and holographic effects
- [ ] Upgrade and combat animations
- [ ] Combat, equipment, upgrade and menu sounds
- [ ] Tutorial and help screens
- [ ] Tests for BP, affixes, GAs, enhancement and Transmutation
- [ ] Tests for persistence and upgrade failures
- [ ] PvP balance testing and multiplayer load tests
- [ ] Bug reporting
- [ ] Public testing release
- [ ] Version tracking, updates and patch notes

## Recommended development sequence supplied by the user

Garage/character panel → equipment generation → database persistence → inventory/comparison → workshop → BP calculations → stats/skills → AI testing → PvP → PvE → economy/crafting → multiplayer/community → polish/balance/release. Confirm each next task with the user, including any changes in phase order.

## Binding design rules

Preserve approved designs and established BP rules. Equipment BP max 255. Five natural affixes; rare sixth only through Tempering. At most five GAs, improving existing affixes, each displayed as one filled purple star. Enhancement max +12. Two sockets max. Ten gem ranks; rank 10 gives 15 BP each. Transmutation max five stages; each success adds 10% to all item stats, continuation odds decrease and failure can permanently lock equipment. At most two Crafted Mythics equipped. Eligible Legendary/Mythic items may have unique abilities.

Persist all generated properties; never reroll on refresh. Validate equipment changes on the server. Persist currencies, upgrades and inventory. Build for real multiplayer PvP. Preserve undecided numeric ranges, prices, material costs and RNG odds until approved; do not invent final balance values.

## Current multiplayer delivery scope

Friendly 1v1 rooms on the selected server. The host simulates the existing combat; a guest replaces an AI seat and AI covers guest disconnects. Saved builds are read from the database; only equipped gear is shared. Room state persists in the existing friend_rooms table. Consumables are practice copies for these unranked matches; no progression, loot or ranking writes. This is not authoritative competitive combat or 10-player online Battle Royale. Those remain future checklist work. The owner enabled public access on October 26, 2026. Game account authentication and administrator checks remain enforced.

## October 26 — Progression and rebirth

The current progression rule is level cap 140 with a maximum of 3 rebirths. Diablo IV remains a balance reference adapted to IRONCLAD; see BALANCE.md for sourced numbers versus custom tuning.

Implemented persistent XP with server-calculated encounter rewards, weighted enemy-tier loot, level-dependent life/damage, layered armor and six resistance ratings, toughness, and 35% repair kits. Explore now includes the Rebirth Chamber: level 70 resets to level 15 with cumulative +1% life/damage and +5 BP, through 3 rebirths, preserving equipment, credits and bank. The garage shows XP and rebirth count alongside the existing centered robot. Regular build saves cannot edit progression. Reward receipts and inventory/XP changes are committed atomically with revision checks.

Tests cover level thresholds/overflow, all 3 rebirths, legacy-cap normalization, persistence after database reopen, retained equipment, forged progression, old-cycle claims, duplicate claims, rollback on failure, server-derived reward snapshots, character comparisons, AI and friendly multiplayer. Match outcomes are still client reported; authoritative combat validation remains a later PvP requirement. Workshop odds, new gem effects/material costs, complete affix generation, economy balancing and additional skill systems remain open.

## October 26 — Combat stats made obtainable

Added 18 slot-eligible combat affixes and five unique natural rolls on new items. Actual effects and comparison values cover armor/damage, crit/haste/dodge, block, cooldowns, energy capacity/cost/generation, life on hit/kill, thorns, Lucky Hit, Vulnerable damage, physical resistance, movement and healing. Fixed flat damage being ignored by explicit weapon base damage. Kept existing item cards and saved rolls. Added tests for 5,000 slot/rarity rolls, every new affix effect, database persistence, damage/recovery guards and Battle Royale parity. Remaining stat systems are tracked in STATS-STATUS.md.


## October 26: inventory and arena expansion
- 33-slot backpack, 11 columns × 3 rows, hover/focus/tap details with equip and comparison.
- Server rejects new loot/withdrawals at 33; old overflow remains accessible, never truncated.
- Ranged pulse/rail/scatter and melee sword/bat/hammer weapon metadata persists with drops.
- Live melee range, cover checks, criticals, dodge/block and equipment effects; AI closes distance.
- FAQ in game navigation and newspaper, equipment guide and common save/reward issues.
- Explore Text Arena: turn-based practice using a snapshot of equipped stats, Attack/Guard/Recover/Retreat.
- Text Arena is currently session-only practice: no persisted battles, XP, loot or currency rewards.
- Verified database, combat, NPC AI, multiplayer and rarity regressions plus browser grid/overlay/FAQ/text turns.


## Current next work — reviewed October 26
Completed this pass: combined equipment type/slot/rarity/search filters; clear filters;
matching item count and empty-state guidance; pinned item details take keyboard focus,
Escape/Close returns to the originating tile, and filter changes dismiss stale details.
Existing 33-slot shape and overflow pages are preserved.
Verified by test-character-preview.mjs and browser navigation/keyboard checks.

Phase 1 remains open for unified consumables/material inventory and resource balances.
Phase 2 has working rarity generation, persistence, BP markers and display rules.
Automatic GA generation, obtaining sets/unique abilities through loot and the complete
economy/workshop remain unfinished. Existing reference-item behavior alone does not
complete those checklist entries. Next implementation target: server-owned material
inventory and salvage, keeping undefined recipe quantities and costs explicit.


## Materials and salvage — implementation
- Persistent shared Scrap vault scoped to the selected server, visible in Bank and character resources.
- Blacksmith review/confirm/cancel, exact yield preview, consumed-upgrade warning and result feedback.
- Server-owned yields; atomic item removal/material credit; equipped/loadout/socketed-gem protection.
- Tests cover all five rarities, database reopen, forged balances, duplicate/revision requests, and failed writes.
- FAQ documents salvage. Consumables/materials are still separate from the 33 equipment slots.
- Next: material spending/recipes and additional resources; these remain uncompleted and their costs undefined.


## Starter crafting — implementation
- Blacksmith recipe selection, ten slots and ranged/melee weapon choices.
- Review/confirm/cancel with exact shared Scrap cost and remaining balance.
- Common/Uncommon/Rare recipes generate and persist actual Crafted equipment.
- Server owns costs, rarity, RNG and IDs; full inventories and insufficient balances rejected.
- Database tests cover failed writes, duplicate revisions, forged price/rarity, and reload stability.
- Higher-tier equipment, gem recipes and upgrade costs remain separate unfinished work.


## Inventory categories — October 26
- Garage inventory now switches between Equipment, Consumables and Materials.
- Equipment retains its 33-slot grid, combined filters, comparison and item overlay.
- Consumables display the selected character’s existing Repair Kit/Energy Cell stacks and build-derived recovery.
- Materials display the existing server-shared Scrap vault and links to Blacksmith/Bank.
- Category changes dismiss stale item details; service pages always return to equipment operations.
- These are views of existing saved values, not a second inventory or new resources. Consumable earning/spending still uses the existing client-driven combat system; server-authoritative consumable accounting remains unfinished.
- Every future published change must include a fresh source-code ZIP download (user request).
# Hall of Fame delivery

**COMPLETE (code):** public active-world Battle Power rankings, indexed projection, synchronization, pagination, search, guest navigation, safe public API, administrator backfill, and a protected operations page that reports projection coverage and runs bounded reconciliation batches.

**PARTIAL (operations):** the ranking schema migration is live on Site version 89 and immutable archive seals are live on Site version 94; the authenticated initial backfill must still run to completion before the live feature is marked complete.

**COMPLETE (code):** bounded read-only browsing of completed Seasonal and Blitz world rankings by preserved world and round identity.

**COMPLETE (code):** guest public robot profiles linked from ranking names; the server resolves the matched character privately and returns only deterministic world rank, a canonical Battle Power component breakdown, equipped components, canonical server-derived combat statistics, allocated attributes, and selected combat abilities.

**COMPLETE (code):** round rollover atomically seals the final ranking entry count; backfill skips sealed worlds so completed records remain immutable.

**PLANNED:** additional registered ranking categories.

# Public competitive vision

**COMPLETE (code):** the guest homepage uses a full-bleed Ironclad robot hero with a concise game introduction, a Hall of Fame link, and a dedicated credential/ChatGPT login card. A single row shows Seasonal, Blitz, and Eternal from the current world registry, including round numbers, actual cycle end dates, and remaining days where applicable. The former lower feature, guild, and world marketing sections were removed at the owner's request; future systems remain described in the roadmap rather than as playable homepage features.

**COMPLETE (code):** the reference-inspired public header provides centered HOME, HOF, and ACTIVES navigation plus a far-right registration action. `/actives` reads the existing server presence projection with a five-minute window and publishes only callsign and active-world fields.

**COMPLETE (code):** `/login` shares the index page's public header, robot hero, translucent content panel, and secure account-card styling without changing credential, ChatGPT-provider, or validated return-path behavior.

**COMPLETE (verification):** automated checks, production build, local desktop/390px QA, and published desktop/390px smoke checks pass on Site version 112.

# Centralized administration

**COMPLETE (code):** protected read-only player directory with bounded account/callsign/username/character search, selected-world and save coverage, presence timestamps, and projected-character links. Authentication secrets, emails, IP data, sessions, and raw saves are excluded.

**COMPLETE (code):** protected read-only player-activity log with bounded search, category/world filtering, and a 100-event query ceiling. It uses the existing per-player activity ledger; separate system-event storage remains planned.

**COMPLETE (deployed):** centralized administrative audit ledger and protected 100-event viewer. Server-setting updates, announcement publication/removal, and controlled test-item grants write bounded records containing operator, action, target, world, summary, and timestamp. Failed revision-checked item grants cannot create false audit entries. Migration `0023_dizzy_mister_fear.sql` and its live table were verified on Site version 103.

**COMPLETE (code):** explicit permission identifiers now guard every current administration page and API mutation on the server. Existing `ADMIN_USER_IDS` operators retain Owner access. Proposed lower staff roles receive no inferred permissions and cannot be assigned until their grants and assignment authority are approved.

**COMPLETE (code):** the administration sidebar now labels unfinished modules as non-interactive planned work while retaining direct navigation to every implemented control area.

**COMPLETE (code):** private account notes are permission-scoped, server validated, limited to 1,000 characters, and record create/delete actions in the administrative audit ledger.

**PLANNED:** suspension/bans and their required policy, enforcement points, and administrative audit trail.
