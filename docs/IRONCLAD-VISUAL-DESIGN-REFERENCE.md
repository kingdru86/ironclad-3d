# IRONCLAD — Visual Design Reference (November 2026)

## Status and precedence

The five user-approved mockups for **Login**, **Garage**, **Chatroom**, **Explore / Wastelands**, and **Turn-Based Battle** are the **canonical visual direction** for the Ironclad user interface. Use their layout hierarchy, mood, component treatment, and shared shell when implementing new pages or redesigning existing ones. They are reference images, **not evidence that pictured systems, prices, stats, events, class builds, currencies, inventory size, or timers exist in code**.

Priority: real game security/data models > implemented gameplay rules > approved visual reference > incidental placeholder captions in mockups.

## Global visual language

- Industrial dystopian sci-fi: worn gunmetal, mechanical seams, matte charcoal backgrounds, steel bevels, rust, restrained sparks and orange atmospheric lighting.
- Palette: primary black/charcoal `#0b1119`, layered panel `#151f2d`, border `#4b5b6b`, ember orange `#eaa34b`, bright accent `#ffb45f`, signal red `#e3534d`, cobalt/cyan `#45b8e8`, positive green `#64d98d`, off-white `#e8eef7`.
- UI typography: heavy condensed display headings, compact uppercase micro-labels, readable standard text for game logs, forms and stats. Orange for interactions, not every element.
- Consistent global top navigation, logo, current page highlight, server/world identity, selected robot and accurate account resources.
- Strong panel hierarchy: bevelled header tab, crisp 1px borders, visible controls, deliberate spacing, full-height desktop command-center layout.
- Use the already-supported responsive Next.js/CSS infrastructure. Prioritize legibility and speed, not copying a bitmap into the UI.
- Do not invent real player metrics, “online now” counts, inventory capacities, timers, currencies or bonuses. Mockup numbers are illustration only.
- Respect reduced motion, accessible focus styles, contrast, mobile viewports and screen readers.

## 01 — Guest Login

- Large post-apocalyptic robot/industrial landscape framing a central illuminated sign-in card.
- Visible **IRONCLAD ROBOT ARENA** identity, separate access to registration and public game information.
- Guest pages **must not render the Social Dock**. No locked/empty dock placeholder required; optional explanatory text may advertise the feature without displaying the dock.
- Implement login form consistent with the actual supported sign-in/session flow. Never introduce fake username/password input if the service uses another authentication method.

## 02 — Garage

- Hero composition: character robot on a lit workshop platform, inventory/equipment grid to the right, equipment slots and loadout shortcuts to the left, combat stats and upgrade actions in stable side panels.
- Important primary tabs: Equipment, Modules, Cores, Cosmetics; only show live controls for capabilities that exist.
- Gear color indicates actual item rarity, not decorative/random colors. All stat values originate from character saves.
- Useful quick actions may link to the existing Blacksmith, Gems, Inventory and Training systems.
- Preserve selected server and character when navigating.

## 03 — Explore / Wastelands

- Explore is the **town hub** with services: Blacksmith, shop, bank, marketplace, bounties and Arena.
- Forge City and Wastelands use the same grouped destination registry at `public/game/explore-nav.json`. Add Quests or another left-sidebar destination only when its playable route exists. On phones, the sidebar collapses behind a Destinations button.
- Wastelands is the separate text-based wilderness expedition experience. Distinct regions, active discovery scans, world events and personal discoveries.
- Permanent Hall of First Discoverers per server. Discoveries can be secret, public rumors or revealed. Announcements never leak hidden location identities.
- Four current access regions: Rustbelt Outskirts (Lv1+), Scrapyard Expanse (Lv10+), Dead Highway (Lv20+), Forbidden Wastes (Lv35+); all gates enforced server-side.
- The UI's active world event panels must distinguish recorded discovery announcements from not-yet-implemented real-world boss countdowns.

## 04 — Chatroom and Persistent Social Dock

- **Authentication is mandatory for the dock. It is completely absent on logged-out public pages.** Render its server shell only after validating the logged-in session; its APIs must independently validate identity.
- Fixed, compact bottom toolbar on authenticated pages. Four primary buttons: Messages, Chatroom, Friends, Alerts. Use red unread counts only from real data, not static examples.
- Expandable and dismissible panels above the toolbar. Provide enough bottom clearance for page content, combat buttons and mobile safe area.
- Global chat across the Ironclad platform, Server chat scoped to the selected world, private messages between pilots; guild/party/trade tabs may appear once real roles and channels exist.
- Chatroom: readable chronological message rows, player identity, timestamps, conversation input. Make room for moderation, spam controls and report/block workflows before broader public launch.
- Messaging: send and read state, pilot recipient, friend invitations and online status. “Online” is based on actual verified presence, never a fabricated counter.
- Alerts: system broadcasts, world-first records, and eventually guild/trade activity when those modules are implemented.

## 05 — Turn-based Battle

- Cinematic battle scene featuring both robots, left player panel, right enemy panel, turn counter, combat log, action/skill area and resource/status displays.
- Preserve **server-authoritative text-based** turn combat. User actions: Attack, Skills, Items, Run (PvE only). Expand to Defend only when combat backend supports that exact command.
- Show real health/energy, statuses, class skills, loot and turn data. Match the actual turn engine; no mock abilities, actions, cooldowns or “End Turn” semantics unless implemented.
- World boss and dungeon labels belong to the Wastelands encounter only when there is a real server-owned dungeon/boss instance. Arena PvP remains a separate mode.
- Social Dock remains unobtrusive during combat, collapsed by default when needed and never overlays essential commands.

## Implementation order

1. Lock the shared visual tokens, global shell and **authenticated-only** social toolbar.
2. Polish the Wastelands dashboard, region selection, discovery notices and hall records.
3. Rework Garage around the existing character renderer/equipment grid without changing save semantics.
4. Refine actual turn-based combat panel and logs.
5. Align login/public pages with matching branded style, without exposing any authenticated UI.
6. Run responsive, accessibility, authentication/session expiry and server-isolation tests before deploying.

## Reference record

Approved by the project owner in the current development conversation:
- Login mockup: industrial mech hero and central sign-in.
- Garage mockup: lit mech platform, equipment and stat command panels.
- Chatroom mockup: large messaging panel with channel navigation and fixed dock.
- Explore mockup: world-first discovery banner, wasteland regions and server event feed.
- Battle mockup: mech-vs-mech turn-based confrontation, status panels, battle log and bottom dock.

The actual source images originated in the conversation and are not stored in this repository; this document records their implementation requirements rather than claiming the images themselves have been committed.
