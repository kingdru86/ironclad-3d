# IRONCLAD Master Development Checklist

## OWNER DEVELOPMENT ORDER — 2026-12-14 (current)

The owner approved the following sequence for the existing browser game. AI development is deferred until the final phase; preserve existing AI functionality without expanding it. Hosting is being prepared independently.

1. Staff Panel & Administration — current priority.
2. Character & Equipment.
3. World Management.
4. Economy & Trading.
5. Combat & Exploration.
6. Guilds & Territories.
7. Player Communication.
8. AI Players.

Staff Panel starts with four default ranks (Owner, Administrator, Moderator, Support), additional custom ranks, granular server-enforced permissions, audited rank assignment/revocation and protected owner access. Next complete player/character management, item tools, world administration and logs. See ADMIN-SYSTEM-ROADMAP.md. Preserve current game data, auth, design and mandatory Codex Probe QA requirements. Do not mark implementation complete without evidence.

## MANDATORY OWNER QA DIRECTIVE — CODEX PROBE PLAYS LIKE A HUMAN (2026-11-30)

**Every implemented add-on, new feature, bug fix, gameplay rebalance and user-facing change must be tested end-to-end by operating the existing `Codex Probe` QA player account in the actual game, whenever the test environment and account access are available.** Do not treat unit tests, successful API responses, compilation, seeded database fixtures, or an admin-only shortcut as a substitute for the player journey.

- Sign in as the **existing non-admin QA account**, select the appropriate world and saved `Codex Probe` robot, and use ordinary player pages/actions (Garage, Explore/Wastelands, PvE, Arena/PvP where applicable, Trader, Forge, inventory/equipment, rankings, world switching). Exercise changed features as a real player would, including normal failure paths, available currencies/materials, eligibility and session/reload behavior.
- Acquire credits, XP, materials, loot and equipment legitimately through normal game actions. Do not inject levels, BP, wins, items, currencies, or database flags to manufacture a passed test. No privileged API bypass or identity forgery. For functionality unavailable to the existing character, progress through prerequisites or state an honest test blocker.
- Verify before/after persisted state after refresh, logout/re-login and switch-back where relevant. Check XP, credits, inventory, item changes, BP, wins/losses, saved actions, Hall of Fame and transaction outcomes against actual gameplay.
- Check negative/security paths when applicable: insufficient funds, invalid equipment, inaccessible content, duplicate reward/sale/purchase claim, stale revisions, cross-world isolation and authentication boundaries. Retain existing QA records and real player data.
- Use a matrix: Seasonal, Blitz, Eternal where applicable; desktop and narrow-phone UI where supported; initial and subsequent actions; a real encounter/upgrade/transaction; reload persistence. **Do not claim an add-on works across all worlds unless each relevant path was actually verified.**
- If Codex has authorized access to a browser/computer automation/testing environment, actually drive it through the user interface. API/database checks are supplementary evidence, not a stand-in for visible gameplay. If access to the existing QA account or deployed test build is unavailable, **do not request, copy, log or commit passwords**; flag the blocker and clearly distinguish code-test success from unperformed gameplay QA.
- Prefer a staging/test world when a change is destructive, expensive, competitively unfair or might affect other players. Do not reset the persistent Codex Probe character, modify other users, disrupt live worlds, or trigger irreversible market/PvP actions merely to test.
- For each PR, include concrete test evidence: build/version or commit actually exercised, exact player journey, observed before/after values, resulting saved state, screenshots/logs where allowed, regressions, and remaining coverage gaps. Only mark checklist boxes complete after evidence. GitHub merge is not live Site deployment.
- **New autonomous-bot add-ons:** additionally verify AI behavior without human presence and compare outcomes against Codex Probe gameplay; do not count the bot simulation alone as a real-user test.

Existing checklist records successful Codex Probe registration, PvE fight with reward claim, equip, duplicate-claim rejection and genuine Trader sale. **Reuse that existing account**; these historic passes do not automatically verify future add-ons.

- [x] December 11 QA access handoff: `docs/QA-ACCESS.md` and `scripts/qa-api.ps1` let development agents running as this Windows user use the existing DPAPI encrypted password. At the owner's request, the encrypted file is committed under `qa/` so same-profile clones can use it. Live login, `/api/account`, and a read of the saved Codex Probe robot returned HTTP 200. A cross-origin endpoint was rejected. No plaintext QA password or cookie is included in source control or the public build.
- [ ] Codex Cloud QA handoff: use `scripts/qa-copy-password.ps1` to place the existing QA password into the account's Codex Personal vault as `IRONCLAD_QA_PASSWORD`, and use `scripts/qa-api-cloud.mjs` from a Cloud task. The helper can be code-tested locally, but Cloud access remains unverified until the owner saves the vault value and publishes a runnable Ironclad environment. Keep the vault value and session cookies out of the repository.

## OWNER DESIGN UPDATE — 2026-11-29: WORLD BALANCE + AUTONOMOUS BOTS (DOCUMENTED, NOT IMPLEMENTED)

The owner wants **admin-editable per-world progression/economy/BP balancing** and **individualized autonomous standard bots + agency characters** with editable personality sliders, optional custom behavior arguments, varying play schedules, and genuine actions even without humans online. Full Codex specifications:

- [World Balancing & Admin Configuration](./WORLD-BALANCING-DESIGN.md)
- [Autonomous AI Players & Agency Rivals](./AI-AUTONOMOUS-PLAYER-DESIGN.md)

Confirmed target: **Seasonal 2,000 BP, Blitz 2,000 BP; Blitz 4.5× XP, credit rewards and fixed NPC-controlled credit costs**. Eternal is permanent with considerably higher future level/rebirth caps; 25,000 BP, level 140 and 20 rebirths are **proposed initial tuning**, not irreversible owner-approved limits. Blitz 1.5× drops/materials remains a **proposal**. No new BP/cap implementation or live deployment was performed by this documentation.

- [ ] Design trusted, database-backed per-world balance configuration and admin editor; validate values, staging, permissions, audit history, rollback, migrations and real BP correspondence.
- [ ] Add persistent per-bot personality sliders, presets, custom-rule compiler/preview, unique behavior profiles, and an authorized admin editor for all 10 standard bots plus 6 named agency rivals per world.
- [ ] Make standard and agency AI genuinely active independently of human presence via a reliable server-side scheduler with idempotent claims and bounded missed-turn handling; browser refresh should be a safe fallback at most.
- [ ] Test varied AI strategies (PvP obsessive, farmer, slow starter, power leveler, adaptive) with genuine combat/reward/equipment outcomes and independently variable time budgets; never fabricate wins, levels, BP or HOF ranks.
- [ ] Simulate 8-month Seasonal, 5-month Blitz and long-term Eternal progression before locking nonapproved multipliers and extended Eternal caps.

**Priority / sequencing:** These are owner-approved design requirements for Codex to read. Preserve the beta-stability release gate and reconcile scheduling work with the most recent real-world live verification above. Do not claim implementation, tests, or production deployment solely because these specs exist.

## LIVE RELEASE CHECK — 2026-11-29

- [x] December 7–11 scheduler recovery: the last confirmed successful GitHub agency workflow run was December 4, and hosted agency leases were stale for roughly 16 hours. Site version 201 added a private timestamped HMAC cron path alongside GitHub OIDC; authentication unit test, TypeScript, and production build passed. The owner's Docker host now calls it every five minutes. A signed manual request advanced 18 agency rivals across three worlds; a repeated same-lease request advanced zero, and an unsigned POST returned 401. By December 11, 873 cron attempts were logged, with two transient network/DNS failures followed by successful bounded catch-up. All 18 agency save versions rose from about 201–203 to 4140–4141 and had fresh independent timestamps on Seasonal, Blitz, and Eternal. Sustained scheduler cadence is verified; AI decision quality, economy behavior, resets, and long-term ranking placement remain separate checks.
- [x] December 11 standard AI scheduler increment: the trusted cron endpoint now advances the ten named ordinary pilots per active world without player presence, using a separate world lease and retaining the human heartbeat fallback. Isolated schedule, duplicate-lease, world separation, route, TypeScript, and production-build checks passed. Hosted Site version 203 created all ten on Blitz and Eternal without a human, with 16 total AI per world and independently advancing saved versions; hosted version 204 retained all 48 AI saves. Long-term decision quality and balance remain open under Priority 1.
- [x] December 11 AI playtime limit: each of the 16 AI rivals per world receives a stable, staggered UTC daily active window of 3–6 hours, with a hard six-hour maximum. Scheduled and human-presence fallback turns both honor it; resting rivals retain saved progression and Hall of Fame entries while leaving Actives. Planner and inactive-window integration tests, TypeScript, and production build passed. Hosted Site version 204 deployed; a signed scheduler run advanced 15 of 48 saved rivals, all inside their windows, while all out-of-window versions remained unchanged. Human-equivalent decision quality and long-term rank fairness remain separate open work.

- [x] Fix password registration on production Cloudflare Workers. A single 600,000-iteration PBKDF2 call was rejected by its 100,000-iteration limit. PR #48 chains six bounded operations; live Site version 188 accepted a new disposable QA account, then password sign-in and `/api/account` both returned success. Passwords and sessions remain server-side; the QA password is stored only in an encrypted local development file.
- [x] The owner identified the existing KINGDRU account. Site version 190 added its exact trusted user ID through the secret `ADMIN_OWNER_USER_ID`, preserving the protected `ADMIN_USER_IDS` allowlist; the QA account remained denied even when it supplied a forged identity header. Owner login and visible admin access still need a signed-in owner check. No access is granted by callsign alone.
- [x] The QA account selected Seasonal, created Codex Probe with three class starter items, reloaded the saved robot, won a 41-turn rookie PvE battle, claimed 60 XP / 38 credits and an equipment drop, and equipped that drop with the saved revision increasing. Repeating the claim returned 409 and did not change XP or credits. Wastelands, Trader, Forge, Arena challenge and mobile checks remain separate beta gates.
- [x] The initial ten named standard pilots were stuck at level 1 / 4 BP because starter fights took hundreds of turns. Sites 189, 191 and 193 corrected bounded combat pacing and shared weapon damage. Timed hosted presence checks then advanced every pilot through real victories: Seasonal Hall of Fame reached levels 2–7 and BP 7–29. Public records in Site version 194 expose the saved encounters and win/loss counts. Long-term pacing and independent scheduling are tracked separately.
- [ ] The agency workflow requests five-minute runs, but GitHub's recent successful schedule timestamps were separated by roughly 5–10 hours; at 21:03 UTC November 30 its latest observed run was still 13:29 UTC. The production bundle contains a five-minute native Worker cron declaration, but the available Site logs showed no scheduled event, including the latest 120-minute window. Site version 189 added a lease-limited Actives/Hall of Fame fallback. The signed workflow now offers ten bounded catch-up minutes, with the database lease keeping on-time runs at five ordinary turns. This mitigates missed turns but does not satisfy reliable unattended cadence. Keep Priority 1 autonomous scheduling open.
- [x] Site version 191 corrected equipped weapon damage to the combat scale and safely scales both sides once in older low-level battle snapshots. A hosted rookie fight started with 62 player damage instead of 6 and finished in 41 turns. After genuine presence ticks, nine of ten regular AI pilots reached level 2 and their Hall of Fame BP ranged from 4 to 18; longer-term variety and autonomous cadence remain open above.
- [x] Site version 192 fixed NPC Trader resale of genuinely found equipment drops. The server and UI derive a conservative value from the existing basic vendor price for generated items, including older drops; legacy items without balance values stay unpriced. Database tests passed. On the hosted Site, the QA account sold an earlier earned item for 30 credits, reloaded with the balance increasing from 38 to 68 and the item absent, and a duplicate sale returned 409. Broader Trader purchase and mobile workflow checks remain separate beta gates.
- [x] Site version 193 gives named regular AI pilots bounded, distinct play cadences while a human is active. No direct XP or BP is assigned. After two hosted active visits, Seasonal Hall of Fame showed the ten pilots at levels 2–5 and BP 7–27, with saved identities and rankings intact. Their longer-term progression balance still needs observation.
- [x] Site version 194 displays saved AI encounter and win/loss counts on public robot profiles. The hosted Orion Axiom profile returned 34 encounters, 32 wins, 2 losses at level 7 / 29 BP. Untracked total damage and fastest-victory values display as dashes; human profile tests still pass.
- [x] Site version 195 filled an empty Wastelands world with one starter Raider Camp and dungeon, preserving existing saves and admin-disabled locations. The hosted QA robot discovered both on consecutive eligible scans; an immediate repeat returned 429. It defeated and claimed both camp stages (40 and 104 turns) and both dungeon rooms (39 and 105 turns). Cleared stages, weekly/daily reset dates, XP, credits and items persisted; premature replay returned 409. Camp occupation and procedural stored dungeon layouts remain open core work, so Wastelands as a whole is not complete.
- [x] The hosted QA account bought a Repair Kit from the NPC Trader with earned credits: balance 68 → 18, supply 3 → 4 after reload, and a duplicate purchase returned 409. The signed-in desktop/phone Trader UI still needs direct review.
- [x] The hosted QA robot challenged NSA in Seasonal through server-owned turn combat. It lost to the stronger rival, the saved NSA challenge record increased to one win, and repeating the completed turn returned 409. Fairness across level ranges and sustained ranking remain open.
- [x] Site version 197 links a human callsign in Actives to the selected robot's existing public profile in that world, falling back to the first ranked robot when no selection exists. Profiles remain unlinked for accounts without a public robot. Selection, world isolation and fallback tests, TypeScript and production build passed. The signed-in QA account sent a presence heartbeat, appeared in Actives with a robot-profile link, and loaded its Codex Probe profile with stats (HTTP 200). Mobile tap layout remains a separate visual check.
- [x] Sites 198–199 made the public header's Login and Register buttons the same size. Browser measurements showed 118×48 px at desktop width and equal 39 px heights at a 390 px phone viewport. The hosted phone screenshot exposed crowding against the brand, so Site 199 moved the equal buttons onto their own row; the final screenshot showed the brand, both actions and navigation without overlap. Both production builds passed.

## OWNER UPDATE — 2026-11-23: AGENCY NPC PROGRESSION AND NAVIGATION

The owner's latest direction supersedes the static-agency deferral below. The six fixed NSA, CIA and FBI characters should play autonomously on each active world, earn progression through normal combat and transactions, appear in Actives and compete in the Hall of Fame. Top ranks are a balancing goal, never a fixed position, free BP grant, or special new-round advantage. Preserve existing saves and ordinary human round rules. The main in-game navigation should be Newspaper, Garage, Explore, HOF and Actives; Arena, Forge Workshop, agency challenges and other destinations remain reachable through Explore or contextual links.

- [ ] Run agency turns independently of human activity on a bounded server schedule. GitHub Actions has a signed five-minute dispatch path (PR #40) and a fresh workflow identity (PR #44). By November 29, 15 scheduled runs have succeeded and advanced live tick leases across all three worlds, but the last observed runs were separated by hours rather than five minutes. Verify sustained cadence, saved XP/gear/BP movement, and the long-term ranking target before marking autonomous operation complete.
- [x] Simulate all six fresh agency classes through 48 hours of ordinary combat and equipment decisions with reproducible randomness. Each earns victories, XP/levels and gear; defensive AI now uses its shield/heal technique when hurt instead of spending healthy turns on it. Local agency, AI, battle and TypeScript checks pass; live sustained progression remains open above.
- [ ] Remove AI-only free consumables after victories and purchase depleted Repair Kits and Energy Cells through the normal NPC trader at its current server price. Tests confirm credits are deducted and wins cannot create supplies; deploy and verify against existing live saves before marking complete.
- [ ] Confirm Seasonal and Blitz agency resets start fresh while Eternal and archived records persist; measure leaderboard placement over time before claiming the top-rank target.
- [ ] Simplify the main game navigation while retaining world/character switching, account actions, help and direct URLs. Verify desktop and narrow-phone access.
- [ ] The signed-in header now has Newspaper, Garage, Explore, HOF and Actives on every page, including Home, HOF, Actives, world/character selection and Admin. Arena Gate and Forge Workshop remain in Explore; Agency Rivals are linked from Arena Gate. The Account menu keeps world/robot switching, Field Manual, Admin and Sign Out. TypeScript and production build pass; authenticated desktop and mobile layout checks remain open.

## OWNER REPORT — 2026-11-24: AI PILOTS APPEAR STATIC (OPEN LIVE VERIFICATION)

- [ ] **Primary blocker:** GitHub Actions now delivers scheduled runs, but not at the configured five-minute cadence. Confirm independent time-separated world save versions / levels / XP / gear / BP change without human traffic and diagnose the long gaps. Do not claim autonomous progression is reliable from a single successful run.
- [x] Persist server-recorded last AI action for both standard active pilots and autonomous agency rivals, and expose timestamp/action on the Actives page so the user can distinguish genuine combat, shopping, enhancing and rebirth from an idle nameplate. Prior saves will initially lack the new lastActivity field until their next real AI turn.
- [ ] Validate hosted Actives, public character profiles and Hall of Fame over several genuine scheduler periods, not just an instant page reload; investigate AI stuck in battles, flat rewards, equipment decisions, or standings if saved action timestamps advance without meaningful stat changes.

## ACTIVE DEVELOPMENT DIRECTIVE — 2026-11-23: PLAYABLE BETA FIRST

**Owner's current goal: release a reasonably complete, stable and enjoyable beta soon.** Do not expand into autonomous agency gameplay, criminal/economic simulations or new major modules until the existing playable game and its essential flows are complete and verified. Reduce scope, fix defects, streamline the UI, test thoroughly, and publish a usable beta.

**Authoritative priority order:** This directive supersedes older "Wastelands first", "foundation correction" and autonomous-agency-first work orders elsewhere in this file, README, DEVELOPMENT-ROADMAP.md or past Codex prompts. Older sections remain historical requirements, not instructions to start new features. Codex must not leave beta work to pursue future modules without explicit new direction.

### Priority 1 — Stabilize the beta core gameplay loop (P0, ACTIVE)

- [ ] Verify authenticated login, session handling, server selection, character creation/loading, and persistence across refresh/reconnect; preserve existing player saves.
- [ ] Run complete gameplay journeys: Garage → Explore → Wastelands (hunting, camp/dungeon encounters) → trusted turn combat → single-claim XP/credits/loot → equip/upgrade → level/rebirth → Hall of Fame.
- [ ] Fix blockers in progression, character classes, equipment, Battle Power calculations, inventory/equipment constraints, consumables, victory/defeat, saved battles and rewards. Do not introduce broader systems as a substitute for fixing the core.
- [ ] Verify all three world modes (Seasonal, Blitz and Eternal), save isolation, round rollover/archival and leaderboard ranking consistency.
- [ ] Keep the six agency characters as **existing static, persistent NPC rivals**, each with its fixed name/class and genuine saved equipment. Maintain their player-challenge route, server isolation, Hall of Fame entries and one-time challenge result accounting. **Do not require autonomous agency farming, top-10 occupancy guarantees or agency economic specializations for beta.**
- [ ] Verify actual hosted agency challenges on desktop/mobile; preserve existing agency UUIDs, player data and historical rankings. Existing legacy 300–725 BP tiers are compatibility data, not a new balancing mandate.
- [ ] Fix user-facing errors, impossible actions, duplicated rewards, stale character displays and broken navigation encountered during end-to-end tests.

### Priority 2 — Simplify the global navigation (P0, beta usability)

- [ ] Make top-level in-game links **NEWSPAPER · GARAGE · EXPLORE · HOF · ACTIVES**.
- [ ] Remove redundant top-level **ARENA, RIVALS, FIELD MANUAL, SERVERS and CHARACTERS** links only after confirming alternate access through Explore, contextual UI or the account/world menu. Never strand world/character switching, help, logout, account controls or an essential game function.
- [ ] **Explore** is the sole major hub for Arena Gate, Agency Rivals, Forge Workshop, Wastelands, Trader, Bank, Bounties, Build Lab and other implemented district activities.
- [ ] Keep existing URLs and usable redirects/bookmarks; do **not** remove game pages or backend mechanics merely because a header link is redundant.
- [ ] Test mounted game-frame navigation, reloads, back/forward, selected server/character, desktop and Android/narrow-phone layouts.

### Priority 3 — Finish and verify the unified Forge Workshop (P0, beta usability)

- [x] Blacksmith and Gemworks were initially combined into one Forge Workshop at `/blacksmith` (PR #24).
- [ ] Verify working blacksmithing/crafting, salvage, repair, enhance, endow, socket insertion/removal, gems and any currently approved affix/enchant/temper/transmutation functionality.
- [ ] Retain accurate costs, server-side item restrictions, inventory capacity, save revisions, confirmation prompts and real BP/stat updates; verify refresh/rollback and existing equipment compatibility.
- [ ] Clearly disable or label **unconfigured** advanced odds/features (Greater Affix, enchant, temper, transmutation etc.), rather than inventing probabilities or calling the whole feature complete. Beta does not require finishing every advanced future forge mechanic.
- [ ] After supported Forge actions are successfully tested, remove obsolete duplicate workshop links/screens; retain `/gems` compatibility as needed, and do not delete shared item engine code.
- [ ] Verify the full signed-in workshop experience on desktop and mobile.

### Priority 4 — Release-readiness, quality assurance and beta deployment (P0)

- [ ] Run relevant automated tests, TypeScript checks, build checks, migration checks, no-duplicate rewards/claims and persistence regressions, including agency challenge tests.
- [ ] Verify authenticated hosted gameplay with real test accounts and normal earned XP/credits (not merely seeded fixtures); test Wastelands, Forge, Garage, Arena, Hall of Fame and world selection in the published build.
- [ ] Confirm mobile/Android responsive navigation, equipment inspection, scroll/touch targets, battle controls and error messages.
- [ ] Audit broken links and experimental routes. Keep incomplete or dangerous systems disabled, unavailable, or clearly marked planned.
- [ ] Record Git commit, migration status, deployed Site version, hosted checks, known limitations and source ZIP version. A green PR is **not** proof of deployment.
- [ ] Publish a stable **beta** with the existing gameplay loop, useful navigation and functional workshop; defer optional deep-world systems instead of indefinitely postponing release.

**Beta exit criteria:** A new player can create and persist a character, explore and fight, receive one trusted reward, equip and improve gear, level up, compete in rankings, challenge current agency NPCs, navigate on desktop/mobile and return later without data loss or game-breaking errors. Every required action is deployed and personally/automatically verified. Remaining optional systems may be listed as "Coming later."

### Priority 5 — Post-beta economy foundation (P2, DEFERRED)

- [ ] After a stable beta, build player-to-player market listings, escrow, item transfers, crafting input supply, fees, taxes/sinks and transaction history with atomic, world-scoped settlement.
- [ ] Simulate currency inflation, cheating/duplication, buying/selling edge cases, inventory constraints and seasonal resets.
- [ ] Add craftable/tradable temporary protections only when their target gameplay and balance rules are ready: **1, 3, 6 or 12 hours**, maximum 12 hours, activated via UTC expiry, premium-priced guaranteed NPC shop fallback and independent player-set market prices.

### Late-stage roadmap — SIX autonomous, player-like agency NPCs (P3, DEFERRED UNTIL AFTER BETA)

**Do not implement, schedule or activate these behaviors during the beta push.** Existing static NSA/CIA/FBI challengers and saved Hall of Fame results remain available.

- [ ] Later upgrade the six agency rivals into truly autonomous NPC players, continuously progressing even with zero online humans through the **same** combat, equipment, loot, XP, credits, upgrades, level and rebirth systems as human players.
- [ ] Restore an independently scheduled, bounded, cost-approved runner with worker health, durable tick leases, idempotence, safe pause and world isolation. Earlier code exists in `lib/agency-ai.ts`, but production execution was explicitly disabled in PR #32.
- [ ] Preserve names/classes and saved identities. Seasonal/Blitz NPCs reset with rounds as human players do, retaining only archived previous-round standings; Eternal preserves ongoing progression.
- [ ] Their objective is to remain genuinely competitive near the top of the Hall of Fame, **not** to receive manufactured rank/BP. Design target: at least 85% of hourly samples in top 10 across a rolling 30-day window **per world**; quantify this only after autonomy is running and there is meaningful competitive activity. Human players can exceed them.
- [ ] CIA / CIA HQ: fictional contraband markets, supply, sales, risk and ledger entries after a real black-market economy exists.
- [ ] FBI / FBI HQ: authentic investments, buying low/selling high with real gold, stock, profits **and** losses after a real marketplace exists.
- [ ] NSA / NSA HQ: eligible player bounty/contract hunts; proposed Maim **4 hours** and Contract Kill **8 hours** incapacitation only after a legitimate victory plus configurable status-roll, with PvP eligibility, protections, cooldowns and anti-harassment rules. Not active in beta.
- [ ] Only after complete safeguards and user-approved balance rules, integrate temporary protection items (1/3/6/12 hours max) against NSA and future attack categories; no indefinite shielding or stacking above the cap.
- [ ] Validate world resets, real progression, complete fairness, action history, reward integrity, inactive-player scheduling, budget ceilings and sustained Hall of Fame rank monitoring before enabling NPC autonomy.

### Other future modules — DOCUMENT ONLY, not beta release dependencies

- [ ] **Law Enforcement:** PvE pressure from raids, investigations, arrests, asset seizures and jail; variables Crime Level, Heat, Territory Visibility and Corruption Rating; economic sink and balancing. Probability tables, penalties and live actions are **not** approved for beta.
- [ ] **Business Investment:** alternative passive-income progression through clubs, warehouses, fictional casinos, transport and front businesses; employee hiring, upgrades, revenue, expenses, security and risks. No unlimited offline earnings. Planned until separately prioritized.
- [ ] Guilds, territory control, city stocks/markets, advanced social features and world-boss chains remain post-beta design/backlog work unless individually required for the beta core.

### Repository discipline

- [ ] Fix conflicting headings and directives in README, DEVELOPMENT-ROADMAP.md and Codex task prompts so this beta-first order is not overridden by historical instructions.
- [ ] Review old draft PRs #8, #9 and #11 for useful tested pieces, then close superseded drafts; do not blindly merge stale migrations.
- [ ] Expand CI coverage as beta functionality warrants: navigation, Forge, agency **static challenges**, Wastelands, save integrity and world rollover. Do not make expensive recurring automation a beta prerequisite.
- [ ] Track "implemented in GitHub", "passed local tests", "deployed" and "verified on hosted game" as separate statuses.
- [ ] Stop feature expansion until the stable playable beta is published and its required user journeys pass.

## POST-BETA DESIGN — ELEMENTAL PANTHEON & WAR OF THE TEN THRONES (2026-11-23)

**Design specification: [ELEMENTAL-PANTHEON-DESIGN.md](./ELEMENTAL-PANTHEON-DESIGN.md). NOT IMPLEMENTED. DO NOT INTERRUPT THE PLAYABLE BETA DIRECTIVE.**

- [ ] Ten unique elemental realms — Light, Dark, Death, Fire, Ice, Lightning, Water, Earth, Wind, Poison — each with an independent eight-rank ascension track, realm bonuses, passives, legendary god NPC and exclusive ruler throne.
- [ ] Preserve the original rare death transport: 2% overall eligible-death event, random server-assigned Heaven/Hell/Underworld without player choice, fixed Angel/Demon/Undead ascension reward upon victory; separately design how seven other elements unlock.
- [ ] Ascended/elemental layer adds to ordinary base race, class and class promotions; **one element per character at a time**. No cross-element throne stealing; godhood is permanently element-locked upon winning the realm's legendary NPC encounter (unless a separately approved optional reset mechanic is introduced).
- [ ] At ascension Rank VIII allow **optional** ultra-hard but beatable legendary NPC god challenge. **Loss resets ascension to Rank I**, not base level/class/race; owner-confirmed warning and persistence required. Win establishes permanent realm-specific Legendary Conqueror qualification.
- [ ] **One God per element per world**. Former rulers and realm-matching legendary conquerors may challenge current player ruler in same-element PvP; winner inherits throne and exclusive god perks, loser retains elemental identity and rank VIII. NPC-challenge rank-reset penalty does not automatically apply to throne PvP.
- [ ] Current elemental gods compete **across elements only for the separate Supreme Ruler** title: one Supreme Ruler per world, remaining god of their original element; cannot steal other elemental titles. Losing own elemental throne forfeits Supreme office.
- [ ] Design divine perks, original NPC names, Hall of Fame history, anti-collusion, idempotent title transfers, world reset behavior, balancing and premium reset policy; current percentages and names are proposals, not approved numbers/trademark-cleared brands.

## Core completion tracker (2026-11-15)

The core game is **in progress**, not release complete. This is a historical November 15 snapshot (then-current base `fe4dda7`, PR #19); consult the November 23 active directive above for current priorities. Open draft PRs #8 and #9 contain older social/Wastelands branch work; #11 is a disabled autonomous-world planner and is deferred until after core completion. Existing Wastelands functionality on `main` is preserved.

- [x] AI pilots now enter the same server-calculated Battle Power standings as human robots, with separate saved AI builds and a visible AI label. A single tick commits their saves and ranking projections together. A bounded ranking-read catch-up adds existing saved AI pilots without requiring another human session. Their public profiles show the allowed equipped loadout and attributes; human accounts and rewards remain separate. The Actives page links each active AI pilot to its profile and shows combined activity with explicit human/AI counts. Local database tests verify mixed rankings, catch-up, search, profile details, one tick per world, and inactivity shutdown. Hosted signed-in pilot activity and visual checks remain open.

- [x] Active-world AI pilot foundation: up to ten separate, saved AI characters per world act only following an authenticated human heartbeat on that world. A per-world tick gate bounds actions to once per 45 seconds and keeps AI out of human presence and reward tables. Pilots use the existing combat, XP, credit, drop, equipment, trader and enhancement rules; the public Actives page labels them AI and excludes them from human counts. Local simulation verifies wins, levels, purchases and enhancements; local database checks verify world isolation, duplicate-tick prevention and shutdown after human presence expires. The hosted migration reached Site version 170. Authenticated live activity still requires verification.
- [x] Starter PvE balance correction: enemies now inherit the current equipped item scale, avoiding the legacy unarmed weapon fallback that dealt far more damage than a new player's starter weapon. Local AI simulations verify real victories; wider turn-battle regression and hosted player balance checks remain required.
- [x] When an ordinary dungeon drop and a revealed secret cache compete for the final backpack slot, the unique cache equipment now takes priority. The ordinary drop is omitted from the saved rewards and receipt. The full-bag secret-cache regression previously failed on this case.

- [x] NPC trader local route verification: fixed common class weapon, visor and frame stock; Repair Kits and Energy Cells; server-owned prices and credit deductions; backpack and supply caps; 25% resale on trader gear; revision conflict protection. `scripts/test-database.mjs`, TypeScript and the production build pass for this increment.
- [x] Local browser journey: register a disposable pilot, select Eternal, create a Juggernaut, enter the Shop, buy a class weapon and Repair Kit, then refresh. The stock, credit balance, supply count, and purchased item persisted. The local test character received fixture credits because combat farming was outside this Shop check.
- [x] Consumables and materials are persisted as item records with names, descriptions, stats, quantities, and stack limits. Equipment, consumables, and materials each have a separate 30-slot bag. Server purchases, combat spending, rewards, scavenging, salvage, crafting, and character vault transfers update the records atomically with their legacy counters. Existing saves are migrated on read without discarding quantities. Database and Wastelands route tests cover persistence, full bags, and revision conflicts; signed-in desktop and mobile bag layout checks remain pending. The supply bags now use item icons in their slots, with details on selection and no separate cards below the grid; client rendering tests cover all three icons and both 30-slot bags.
- [x] Trader Shop Buy/Sell navigation: Buy opens the NPC's current stock and prices; Sell switches to the selected character's backpack. The item detail view shows the server-owned resale value and requires confirmation. Existing equipped-item and loadout protections apply. Database, cloud-client, TypeScript and build checks pass; signed-in hosted desktop and mobile interaction still needs verification after deployment.
- [x] Trader stock now shows the Repair Kit and Energy Cell icons and describes the actual fixed-price Buy/Sell flow. The client render test checks both icons. Hosted signed-in purchase and sale checks remain open.
- [x] Repair Kit, Energy Cell, and Scrap icons appear in the character resource summary; combat item controls use the supply icons. Static game asset URLs were versioned for this visual release. Authenticated combat and phone layout review remain open.
- [x] Garage equipment slots are clustered around the existing robot size: four pairs flank its body, with Head and Drive brought near the top and bottom. Alloy, Core Shards, and Data Keys have distinct resource icons. The three pending resources remain display-only until approved item rules exist. Signed-in phone and desktop visual review is still required.
- [ ] Verify trader purchase, equip, sell, refresh and phone layout in a signed-in hosted session before marking the NPC shop complete.
- [ ] Complete the remaining core journey: authenticated onboarding; saved character and equipment; PvE and rewards; persistent Wastelands dungeons and Raider Camps; workshop costs and approved mechanics; essential Arena; desktop and mobile release checks.

Local browser setup required the existing loopback demo gateway, a local-only `ACCOUNT_IP_SALT`, and a freshly migrated local D1 fixture. Direct Wrangler registration initially returned `503` without the trusted address/salt. Production authentication was not changed. The local run does not verify hosted sign-in, resale UI, mobile layout, or the full earned-credit combat-to-shop journey.

Recovery note: `feature/raider-occupation-ascension-20261109` contains a camp-occupation schema and capped Ascension rule tests, but no capture/expiry integration. Its migration is numbered `0030`, which conflicts with the social branch's separate `0030`. Integrate the useful rules only with a new migration number and a fully tested occupation loop; do not apply either `0030` blindly.


## HISTORICAL DEVELOPMENT DIRECTIVE — WASTELANDS FIRST (2026-11-09; superseded by 2026-11-23 priorities)

**Owner decision:** Start building the Wastelands as Ironclad's next playable milestone now. The core loop is **Explore (Town) → Wastelands (Hunt / Discover) → server-owned turn-based PvE → XP, credits and item drops → Garage upgrades → Arena**. This section supersedes the previous "finish every foundation task before any expansion" *work ordering* without discarding necessary class, save, inventory, security and reward-integrity requirements.

### Current branches and release status
- PR #10 merged discovery and hunting into `main` on November 9. The Wastelands base began at Site version 123; the current dungeon and camp build is Site version 139. Hosted migrations `0027` and `0029` are applied. The owner verified the earlier hunt and Android journey; newly added camp replay and dungeon rooms still need signed-in hosted verification.
- PRs #7 and #9 were the draft source branches for discovery and hunting. Their combined implementation now lives on `main`.
- PR #8 (`feature/global-authenticated-social-dock-20261109` → PR #7 branch): draft, separate parallel social work. **Do not let it block Wastelands.** It contains the canonical visual-reference document `docs/IRONCLAD-VISUAL-DESIGN-REFERENCE.md`, which must be included when integrating design work.
- Existing battle/database migration `0027_turn_based_battles.sql` and discovery migration `0029_wasteland_world_discoveries.sql` must be verified/applied in deployment order before releasing their respective endpoints. PR #8 introduces social migration `0030_authenticated_social_dock.sql` separately.
- GitHub commits, automated checks and pull requests **do not mean the hosted Site has been deployed**.

### Approved visual mockups — official design reference (five screens)
**These five owner-approved images are the canonical visual end goal** for new and existing Ironclad screens, subject to real game capabilities. They were provided in the development conversation and **are not yet image assets committed to the repository**. The detailed textual design specification is saved on the social feature branch at `docs/IRONCLAD-VISUAL-DESIGN-REFERENCE.md`; carry that specification into the eventual integrated release.

1. **Login:** Cinematic industrial robot landscape, dark mechanical sign-in panel and bold Ironclad branding. Public information remains accessible. **Never show the global social dock to a guest or expired session.** Use the actual working login providers, not fabricated login controls.
2. **Garage:** Large hero robot on an illuminated workshop platform, equipment on the sides, readable combat stats, inventory, level and upgrades. Bind actual equipped items, inventory and stats; mockup gear names/numbers are placeholders.
3. **Explore / Wastelands:** Town hub for Bank, Blacksmith, Shop, Market and daily functions; prominent Wastelands entry; four regions, hidden sites, first-discovery broadcasts, current server history and event panels. The dark industrial, ember-orange dashboard is our target for new Wastelands UI.
4. **Chatroom and global dock:** Compact fixed bottom dock with Messages, Chatroom, Friends and Alerts; expandable messaging panel with Global, Server and Private channels. **Logged-in accounts only**, server scope where appropriate; visible unread counts must be real. Guild/Party/Trade channels, moderation and rich announcements must not be claimed playable before implementation.
5. **Turn-based Battle:** Cinematic two-robot encounter view with real player/enemy HP and Energy, status effects, turn counter, action/skill/item buttons, combat log and victory/rewards; PVE-only Run/Retreat. Render the existing server-authoritative combat mechanics, not imagined skills, cooldowns or fictitious rewards.

**Shared design:** gunmetal/black layered panels, orange highlights for active selections and primary actions, red for danger/world threats, cyan for energy, green for success, bold legible headers, large touch targets, dark industrial scene art. The real game must stay readable and responsive on Android mobile as well as desktop. Consolidate redundant header/navigation, and keep the authenticated-only dock compact and clear of battle actions. Use small incremental styling changes alongside real feature development rather than delaying all visuals until the very end.

### Wastelands implementation order (priority queue)
- [x] Create discoverable hidden locations, admin Draft/Publish/Disable controls and server-first historical records, originally in PR #7 and now on `main`.
- [x] Create regional randomized hunts using the existing turn-combat endpoint, originally in PR #9 and now on `main`.
- [x] Enforce region gates and server-owned enemy rolls. Use the same selected character and save.
- [x] Apply ordinary-enemy equipment-drop chance (35%) and guaranteed boss equipment; persist the victory loot decision against claim rerolls.
- [x] Verify migrations 0027 and 0029 against hosted D1: the turn-battle tables and all five Wastelands tables are present after Site version 122 deployment. Schema rollback would require restoring a database backup; no destructive rollback was attempted.
- [x] Validate player journey: login → select world/character → enter Wastelands → hunt → turn actions → victory → claim XP/credits/(possible) equipment → Garage stat change, including Android. The owner reported verifying the live journey November 9; this is player verification, not an agent-run authenticated browser test.
- [x] Automatically attempt the existing single-use Wastelands reward claim after victory and when reopening an unclaimed victory; show Garage and Continue Exploring only after the claim succeeds. Keep a retry control for full backpacks or temporary claim failures. Local combat route tests, TypeScript, and production build pass (December 2); hosted authenticated UI verification remains open.
- [x] Test no exploit through multi-tab encounters, repeated claims, server changes, rebirth changes, no gear drops and full backpack. Local route tests cover these cases, including concurrent same-version turns and claims; the owner reported completing the live checks November 9.
- [ ] Expand text events beyond the new one-Scrap scavenging and playable scan ambushes: NPC interactions, salvage variants and environmental consequences remain.
- [ ] Finish admin-created Raider Camps: two-stage patrol/commander clears and UTC daily/weekly or audited manual replay are playable; configurable stages and additional camp rewards remain.
- [ ] Complete persistent multi-room dungeons: two-room sentinel/guardian clears, a perimeter/conduit route choice, entry hazards, daily/weekly/manual replay and public first-clear recognition are playable; additional room objectives and content remain.
- [ ] Add live world boss awakening, dungeon breaks and global consequences only after the encounter/event scheduler is real.
- [ ] Bring the existing Garage, Explore, Battle and public login surfaces toward the five approved mockups as the gameplay stabilizes.

Visual pass (November 9): the approved textual reference is now in `docs/IRONCLAD-VISUAL-DESIGN-REFERENCE.md`. Shared ember navigation, industrial login panels, Garage workshop framing, Wastelands command panels, and Arena/Wastelands combat styling were updated without changing gameplay data or controls. The authenticated social dock remains on its separate draft branch. Browser visual checks, especially Android and the signed-in combat screens, remain open before this item can be marked complete.

Public entry follow-up (November 9): homepage, login, signup, ChatGPT callsign registration, and recovery now share the public header and industrial entry layout. Guest desktop and phone browser checks cover the homepage, login, signup, and recovery without horizontal overflow; the authenticated callsign form and full hosted sign-in journey still need user-session verification. Password-only reset remains unavailable and is labeled accordingly.

Wastelands combat follow-up (November 9): concurrent same-version turn requests now have an explicit regression check alongside duplicate starts and claims. The hunt UI reads each robot's class technique name and Energy cost from the canonical turn-combat state; the button disables when current Energy is insufficient. The route tests, TypeScript, and production build pass locally. The signed-in hunt, reward claim, Garage reload, and phone layout were the outstanding live release gate until the owner reported verification below.

Owner verification (November 9): the owner reported verifying the complete live Wastelands flow and mobile checks. The agent has not independently reproduced that signed-in session. The next content increment adds server-selected, region-specific field reports to scans that find no location; reports award no loot, reveal no hidden site, and do not change discovery probabilities. Scavenging rewards, ambush encounters, persistent objectives, and environmental consequences remain planned.

Raider Camp patrol base (November 9): discovered, published, level-eligible camps can start a location-linked Wastelands fight through the existing combat and reward engine. The server checks the selected world, account discovery, location kind, visibility, region, and level before creating the battle. Local migrated-route tests cover forged and inaccessible camps, victory, refresh, and single-claim rewards. This was the initial patrol step before the two-stage objective below.

Camp patrol history (November 9): the Wastelands API derives each selected character's claimed camp-patrol victories and latest claim time from existing turn-battle records. Unclaimed, defeated, other-world, and other-character battles do not count. The discovered-location card shows this progress after refresh. No second reward ledger or migration is needed.

Two-stage camp objective (November 9): a claimed patrol victory unlocks the Raider Commander, whose claimed boss victory secures that camp for the selected character. Stage progress is derived from the same server-owned battle history; unclaimed victories do not advance it. Existing boss XP, credits, equipment, backpack cap, and single-claim safeguards apply, with no extra reward formula. Published camps use this two-stage sequence. Configurable stages and additional camp rewards are still planned.

Camp replay windows (November 9): Raider Camps configured with daily or weekly resets now reopen at 00:00 UTC or Monday 00:00 UTC respectively. The server stamps each battle with its window and counts claimed victories only within that window; prior battles and reward claims stay intact. The location log shows the next reset in the viewer's local time and lifetime victories separately. `never` remains a one-time clear; `manual` still behaves as a one-time clear until an audited administrator reset action exists. Existing camp configurations need no migration. Local migrated-route tests, TypeScript, and the production build pass; a signed-in hosted replay across a real reset boundary has not been verified.

Dungeon base (November 9): a published, discovered, level-eligible dungeon can now be entered from the Wastelands location log. A claimed sentinel victory unlocks the guardian room; a claimed guardian victory clears the dungeon for that character and replay window. Both rooms use the existing authoritative turn combat, XP, credit, equipment-drop and single-claim rules; the guardian uses the existing boss tier. `never`, daily and weekly replay modes work without deleting battle history. Manual resets, traps, branching objectives, additional dungeon content, and public first-clear recognition remain planned. Local route tests cover unauthorized entry, sequential room clears, duplicate claims, character-specific progress, and weekly window isolation. Signed-in hosted dungeon and mobile checks remain open.

Character activity ledger (November 9): Recent Activity now lists claimed XP and silver separately from battle outcomes, and records earned equipment in the same transaction as successful turn-battle and legacy match claims. Item receipts use the battle/match ID and persistent character ID for retry safety and slot-reuse privacy. Existing reward claims still show XP and silver; equipment received before this update has no historical item receipt to reconstruct. The net silver summary excludes XP and item records. No migration is required. Local newspaper, turn-battle, match-history, database, TypeScript and production-build checks pass; hosted signed-in visual verification remains open.

Explore town hub (November 9): Forge City now presents a compact operations overview and a left destination sidebar. The Wastelands sidebar reads the same `public/game/explore-nav.json` registry, so implemented future destinations such as Quests can be added in one place. Existing district screens and bank controls remain in place. The Explore mobile menu was checked at 390px without horizontal overflow. Signed-in hosted navigation and Wastelands mobile layout still need visual verification after deployment.

Fixed-world administration (November 9): The owner removed the editable server-management section. Staff retains live status for Seasonal, Blitz, and Eternal, plus the other admin tools. The server-management write route is removed; existing world IDs, saved rosters, round archives, and stored settings remain intact. Public world labels derive from fixed modes rather than editable names or server numbers.

Enhancement stats (November 9): Every +1 enhancement now adds 1% of the saved base armor or weapon damage, up to +12, while retaining the existing +1 BP per level. The item card, derived combat stats and public profile use the same effective base-value calculation. Rolled affixes remain controlled by Endowment. The Level 1 Common and legacy items with no base stat still gain BP but have no base armor or damage to scale. Database and combat regression checks cover the calculation; the exact enhancement balance remains a tuning decision.

Wastelands scan history (November 9): Server-generated discoveries and quiet regional field reports now appear in a Recent Scans panel for the selected character after refresh. Entries use the existing private activity table, selected world and persistent character ID; cooldown rejections cannot add extra reports, another character or account cannot read them, and the newspaper still shows only combat and financial activity. The panel shows up to 20 recent scans and the activity table retains only its existing recent-history window. This adds no rewards, discovery odds, new migration, or public location disclosures. Scavenging rewards and ambush encounters remain planned.

Personal first clears (November 9): Raider Camp commander and dungeon guardian victories show their earliest claimed clear date in the selected character's location card. This date is derived from existing battle records across replay windows, separate from first discovery. Unclaimed victories and another character's clears do not count. The public first-clear record is described in the next entry.

Wastelands rewards and first clears (November 9): An unsuccessful location scan now rolls one server-owned outcome: 10% ambush, 25% one Scrap, 65% field report. A successful location discovery still grants no scan reward. All outcomes retain the existing 15-second account/world scan cooldown. Scrap goes to the existing shared material bank, respects its one-billion cap, and uses a save-revision check; Blitz's XP/credit multiplier does not multiply materials. An ambush starts an ordinary server-owned Wastelands turn battle and grants nothing immediately. Its claimed victory uses the canonical tier-based XP, credits, and equipment-drop rules, including backpack capacity and the single-claim ledger; a defeat, retreat or unclaimed victory awards nothing. Public first camp and dungeon clears are written once as `first_clear` events when the stage-two victory reward is claimed, with no extra XP/credits/item prize. The guest Hall of Firsts can browse these by stable world ID without account IDs, private inventory or secret site names. `scripts/backfill-wasteland-first-clears.sql` repeats safely and reads existing claimed victories without changing saves. Remaining Wastelands content includes NPC interactions, salvage variants, environmental consequences, manual resets, branching rooms and hosted signed-in verification.

Historical first-clear reconciliation (November 9): Hall-management staff can run **Reconcile First Clears** from Admin → Wastelands. The server processes up to 25 public camp/dungeon locations per request, looks up each earliest claimed final-stage victory, and adds or corrects the public record only if its timestamp is older. The operation is repeatable, permission checked, origin checked, audited when records change, and leaves battle history and rewards untouched. The separate SQL script supports a controlled D1 backfill when an administrator prefers a database operation. Local route tests cover guest denial, claimed-only inclusion, and repeatability. Live staff execution remains to be verified.

Manual replay (November 9): Published Raider Camps and dungeons configured for `manual` can now be reopened by authorized staff from Admin → Wastelands after a confirmation. Each reset uses a unique idempotency key and a private `manual_reset` world-event record with an audit entry; retries with the same key cannot open another cycle. Active and historical battles keep their original cycle, rewards and first-clear dates. A newly started battle uses the latest staff cycle, and the selected character's location card counts only claimed victories in that cycle. The public world-event feed hides reset tokens. No migration or destructive save edit is needed. Local tests cover before/after progression, original first-clear preservation, guest denial, confirmation, duplicate requests and one audit entry. Signed-in hosted staff action and replay remain to be verified.

Dungeon entry hazards (November 9): The sentinel room now applies a Collapsing Entry hazard of 5% of maximum Life, capped to leave the robot at least 1 Life before combat. The guardian room applies an Energy Surge that drains 10% of maximum Energy. The server applies each effect once when creating the battle, stores the outcome in the authoritative battle state, and displays it after refresh. Retreating or losing does not award anything; a claimed victory still uses the existing XP, credit and equipment rules. Character saves and permanent combat stats are not changed by entry hazards. Local combat route tests cover both amounts, the current combat meters and refresh persistence. These beta hazard amounts remain subject to balance testing; branching rooms and environmental consequences beyond combat remain planned.

Dungeon route choice (November 10): At room one, the player may take the Perimeter route against a Regular Sentinel or the harder Conduit route against an Enhanced Enforcer. The server validates the choice, stores it with the battle, and reads the claimed room-one record to carry that route into the guardian room. The guardian remains Boss tier on either route. XP, credits and equipment still come from the existing tier-based, single-claim engine; no separate dungeon reward formula was introduced. Older room-one records default to Perimeter. Local combat route tests cover both paths, reward claims, refresh, and rejection of browser attempts to change the path at room two. Additional dungeon objectives and signed-in mobile verification remain open.

Secret boss foundation (November 10, partial): Migration `0031_wasteland_secret_branches.sql` adds one optional boss configuration per dungeon and a private outcome keyed by branch, world, persistent character ID and replay cycle. The draft configuration starts disabled with no discovery chance. Staff with Wastelands permission may set an explicit chance below 100%, enable it, and edit with revision checks and audit logging. A successful room-one reward claim rolls once on the server and records either a hidden failure or a revealed branch in the same reward-claim batch. Only the selected character can see a successful current-cycle outcome. The unlocked secret boss uses the existing Boss turn combat, guaranteed Boss equipment eligibility, inventory cap and one-time reward claim. It does not replace the main guardian or its first-clear record. Local tests cover unset chance rejection, permissions, stale edits, private outcomes, forged entry, successful discovery, boss rewards, duplicate claims and replay prevention. **This is not the full secret-content system:** caches, independently configurable unlock conditions, announcement policies and additional room types remain. No production branch is enabled and no discovery/drop percentage has been chosen by Codex. The draft social feature branch also has a migration numbered `0030`; keep its migration distinct when integrating it later. Hosted D1 migration was verified on Site version 150; signed-in desktop/mobile gameplay remains open.

Linked dungeon foundation (November 10, partial): Migration `0032_wasteland_dungeon_links.sql` adds one staff-configured outgoing destination per dungeon and a private character/cycle reveal outcome. A claimed source guardian victory rolls an enabled, sub-100% chance once in the existing reward transaction. The revealed entrance leads to a different published, Secret-privacy dungeon in the same world; destination fights and rewards use the ordinary dungeon engine. The destination is excluded from normal scanner discovery, and the API checks the saved current-cycle outcome before character entry. Existing destination discoveries prevent enabling a hidden link, and a destination cannot be reassigned after player outcomes exist. No live link or chance is seeded. Local tests cover forged entry, character privacy, replay-cycle expiry, chance validation, stale edits, and destination immutability. Further branch types, clues/keys, expanded cache contents, and authenticated hosted/mobile testing remain.

Secret Scrap cache foundation (November 10, partial): Migration `0033_wasteland_secret_caches.sql` adds staff-configured, disabled-by-default Scrap caches to dungeons. A claimed room-one victory can roll a configured chance below 100% and award an explicitly configured Scrap amount to the existing shared bank, capped at one billion. The result saves in the same reward transaction and cannot be duplicated by a repeated claim or refresh. Full material storage preserves ordinary battle rewards and records zero cache Scrap. Successful current-cycle cache awards remain visible in the selected character's Discovered Locations record after refresh. Local tests cover actual Scrap persistence, duplicate claims, full-bank behavior, private records and staff validation. No live chance or amount is seeded. Special resource and gear cache contents, signed-in hosted/mobile verification, and balance review remain.

Secret cache equipment follow-up (November 15, code complete, hosted verification pending): Migration `0035_wasteland_cache_equipment.sql` adds a staff-controlled optional unique equipment grant to the existing cache. A successful configured cache roll uses the encounter's canonical item engine and rarity rules; no extra chance or item balance numbers are introduced. The normal encounter drop has first claim on backpack space, and the cache item respects the 30-item cap. Scrap and item awards can succeed or fail independently when their storage is full. The unique item ID and name are recorded in the private outcome and the selected character's loot activity. Tests cover a full Scrap bank with an item grant, a full backpack with no grant, duplicate claim prevention, private refresh history, and staff configuration. No live cache is enabled.

Current-cycle history follow-up (November 15): Wastelands secret branches, cache receipts, and dungeon objectives now filter to each location's current replay cycle in SQL before bounded results are returned. A regression fixture with 55 newer-timestamp historical cycles confirms that old results cannot hide the selected character's current branch, reward, or key.

Dungeon objective foundation (November 10, partial): Migration `0034_wasteland_dungeon_objectives.sql` records a Conduit clue after a claimed Conduit room-one victory and a guardian key after a claimed guardian victory. Both use the selected character's stable ID and current dungeon replay cycle. Staff may require either objective for entry to a revealed secret boss, while its independent discovery chance remains unchanged. Server-side entry checks prevent forged, other-character, unclaimed and stale-cycle objectives from opening the chamber. Existing branches default to no extra access requirement, and requirements cannot change after player outcomes exist. Tests cover both objective paths, private refresh data, staff validation and locked entry. Clue inventory, consumable keys, larger puzzles and hosted signed-in/mobile verification remain.

Linked dungeon follow-up (November 15, code complete, live verification pending): a successful current-cycle link now gives its selected character a destination location card with room progress, objectives, caches and revealed secret chambers. Accessible chains of linked dungeons use the same persisted outcome checks for entry. Expired upstream links hide downstream cards and entry. Route tests cover a three-dungeon chain, another account, another character, and stale cycles. No live link or chance is seeded.

**Release gate:** Do not merge or deploy based solely on green CI. Verify completed real authenticated gameplay, persistence, privacy, idempotent rewards and mobile usability on the hosted Site. Avoid assigning a new major subsystem until the first Wastelands hunt/upgrade loop passes.

---

## WASTELANDS WORLD DISCOVERY — IMPLEMENTATION TRACK (2026-11-08)

Wastelands is the PvE expedition layer outside the Explore town. Arena, Garage,
and Wastelands share the selected world/character, equipment, and progression.

### Discovery foundation (on main and deployed)
- [x] Server-specific admin-owned locations: dungeons, raider camps, world-boss
  signals, hidden facilities and special events; Draft → Publish → Disable.
- [x] Secure 15-second account/world scan gate, server-side chance and level checks;
  hidden location contents never appear in undiscovered clients.
- [x] One immutable first-discoverer per location; per-account discovery records.
- [x] Secret, rumor and full-public reveal policies; global first-discovery
  transmissions in the Wastelands feed and Gazette.
- [x] Hall of First Discoverers and admin Wastelands location editor.
- [x] Apply migration `0029_wasteland_world_discoveries.sql` to the hosted database; all five tables were verified November 9.
- [ ] Run all regression tests, TypeScript check, production build and actual browser QA.
- [ ] Verify cross-tab discovery race, per-server isolation, privacy and newspaper
  announcements with real authenticated players.

Initial November 9 release (Site version 123): discovery and regional hunting were combined with Arena combat fixes. Migrated SQLite route tests covered level/server gates, personal discovery privacy, cooldown, world-first uniqueness, and a single transmission. Combat route tests covered a saved level-one Outskirts hunt, trusted enemy selection, class-skill victory, XP/credit claims without equipment, full backpacks, and duplicate claims. The 39 relevant unit tests, database regressions, TypeScript, and production build passed locally. Hosted D1 had both `0027` and `0029`. Public discovery Hall returned 200, while guest Wastelands access redirected to login and its API returned 401. The authenticated live hunt and Android layout were unverified at that release; the owner later reported verifying them.

### Expedition gameplay and living world (future milestones)
- [x] Initial **random regional enemy hunts**: server-generated enemy tiers/names,
  existing turn-based PvE combat, shared XP/credits/equipment and anti-duplicate
  reward claims. Pending hosted end-to-end verification, balance, and QA.
- [ ] Rich text-based random events (noncombat finds, ambushes, NPCs, salvage)
  and long-form expeditions with persistent objectives.
- [ ] Expand the playable two-room dungeons with traps, varied objectives, manual resets and first-clear records.
- [ ] **Secret dungeon rooms, hidden areas, chained dungeons and optional secret bosses (owner-approved November 10):** on eligible room exploration/clears, roll a server-authoritative, configurable chance to discover an optional hidden branch. Outcomes can include a secret loot cache, a special resource/gear reward, an entrance leading to a separate linked dungeon, or a sealed/conditional boss room. A secret boss may or may not unlock; access must depend on independently configured conditions (e.g., clue, key, room objective, previous clear, or random successful unlock), never an assumed guaranteed spawn. No secret branch is guaranteed to appear in each run. Preserve ordinary dungeon progress and let the player continue the main route when the secret branch is unavailable or declined. Secret content must stay hidden from unauthorized/undiscovered users until its configured reveal policy allows disclosure. Roll and persist discoveries/unlocks per character, server, location and replay cycle to prevent refresh rerolls, duplicate entry rewards and multi-tab exploitation. Reuse the server-owned combat, idempotent victory claims, inventory capacity checks, public-reveal rules and first-clear history; do not award items for a client-reported discovery alone. Admins must configure eligible dungeons/rooms, weights, unlock conditions, destination links, available rewards, replay behavior and announcements. Exact drop and discovery rates are not approved yet; balance through testing.
- [ ] Expand playable two-stage Raider Camps with audited manual resets, configurable stages and additional approved rewards.
- [ ] World boss awakening, timed dungeon breaks and lost convoys with **actual**
  gameplay consequences, not merely decorative notices.
- [ ] First boss clears, first guild clears, clear-time leaderboards and Hall records.
- [ ] Optional discoverer-controlled sharing, guild intel, and location secrecy.
- [ ] Seasonal-history archiving and long-term event scheduling.

**Release gate:** administrators can create and publish a location; a valid player
can discover it only through authorized server-side scanning; exactly one server
first is recorded under concurrency; secret location content remains private;
the matching announcement appears in the intended server Gazette. The two-room
dungeon base has since passed local encounter/clear tests; world bosses remain planned.

## ACTIVE COMBAT INTEGRATION — TURN-BASED ARENA (2026-11-06)

The turn-based command interface, combat engine, and `/api/turn-battle` route already exist. They are the **intended PvE Arena experience**, not a new speculative design. Complete this implementation before adding more modes or world features, while keeping the class/item foundation priority.

- [x] Wire the existing command menu to class-specific signature techniques; show the selected class technique and Energy cost.
- [x] Disable unavailable turn-based skills and depleted consumables in the menu.
- [x] Bump client script versions for current turn-based UI and progression engine.
- [x] Run automated turn-combat tests (including all class skills) and existing progression tests; fix regressions.
- [ ] Hosted visual/browser test: Garage → Arena, enemy hunt → turn-based encounter, desktop and mobile.
- [x] Verify the selected saved character's equipment, class, BP, stats, and supplies are reflected by the server-generated combat snapshot in the local route/database integration test.
- [x] Verify Attack, class Skills, other Skills, Items, Run, automatic enemy turns, win/lose states, refresh/resume, and revision conflicts in automated tests.
- [x] Verify server-owned XP/credits/item reward claims are single-use and saved safely, including full backpack, server switching, rebirth-cycle changes, and concurrent requests in the local route/database integration test.
- [x] Ensure unsupported battle modes (e.g., Royale, competitive PvP) are clearly labeled unavailable, never misrepresented as their own working match type.
- [x] Deploy and verify in the hosted Site separately; version 121 succeeded November 9, and public route smoke checks returned 200 for `/`, `/login`, and `/hall-of-fame`, plus the expected 401 for an unauthenticated `/api/turn-battle` request.

**Completion gate:** a signed-in player can use the approved turn-based battle template to fight an enemy end-to-end with their own class and equipment, receive valid rewards, then see the resulting saved progress in Garage. Do not mark fully complete until real browser and API checks pass.

November 8 local integration pass: `scripts/test-turn-battle.mjs` runs the actual API route against migrated SQLite tables and verifies selected-character identity, saved equipment/class combat effects, combat actions, refresh, reward persistence, duplicate claims, full inventory, stale supplies, rebirth, slot reuse, and server changes. It also caught and fixed battle response versions being overwritten by the engine state. Hosted authenticated browser flow and battle panel mobile layout still require verification; ChatGPT sign-in encountered the identity provider's security verification in the available browser session.


## HISTORICAL DEVELOPMENT PRIORITY — FOUNDATION CORRECTION (2026-11-06; superseded by 2026-11-23 priorities)

**P0: Complete and reconcile classes, level progression, attributes, items, equipment and their persisted combat effects BEFORE expanding the game.** This supersedes the earlier instruction to make login/session Phase 1 the active first task; keep remaining session regressions tracked, but do not start new PvP, guild, economy, bosses, world expansion, or visual redesign while this foundation is inconsistent.

Implementation order:
1. **Audit the existing source and saved data.** Preserve viable art and behavior, while treating frame artwork separately from the playable class identity.
2. **Fix class creation and progression.** The twelve original equipment classes are selectable again: Juggernaut, Ravager, Railgunner, Phantom, Specter, Lifeforge, Bombardier, Drakon, Zephyr, Aegis, Pyrocore, and Voltstriker. Keep the five newer class IDs compatible with characters already created under them. Verify each class's starter gear, main stat, Garage display, and combat technique.
3. **Apply the latest agreed leveling rules:** level cap **70** and rebirth cap **3**. New characters start from the verified base attributes and earn progression through the existing server-owned XP/rebirth engine. Do not silently restore older 140/5 values.
4. **Implement the four existing attributes consistently** in display, equipment preview, combat and persistence: Strength, Intelligence, Willpower and Dexterity. Keep current verified formulas as the source of truth; proposed carry-capacity, mana, Vitality and regeneration rules remain unapproved until explicitly reconciled. Ensure earned/spent/unspent points cannot be duplicated by respec, rebirth, refresh, or API calls.
5. **Repair item generation, slots, equipping and stat calculations.** Retain all confirmed rules in ITEM-SYSTEM.md (rarity BP, GAs, sockets/gems, enhancement, Mythic origins/cap, set BP, item cards and workshop safeguards); finish per-class slot/weapon eligibility and usable item pools. Preserve the existing Diablo-style affix direction, server-authoritative inventory and equipment state, actual equipped-item stat application, preview-versus-equipped parity, the item detail/hover UI and equipment BP breakdown. Do not fabricate unrecovered drop rates, roll caps, GA tiers or workshop odds: explicitly gate features until their tables are approved.
6. **Migrate and verify existing characters and items.** Include all current level-1 characters, keep existing legitimate equipment and progression, validate character- and server-specific saves, test the live-like migration on fixtures, then verify persistence, inventory capacity, loadouts, class restrictions, and PvE combat results.

**P0 completion gate:** character creation and every class work end-to-end; valid level-1 characters have correct stats/gear; level-up and reborn are bounded and grant correct points; equipped items change real combat stats and carry capacity; item generation/equip/unequip/preview and set/BP/GA calculations are consistent; legacy saves migrate without losing items; desktop/mobile inventory cards work; security tests, type checks and production build pass. Only then resume the next game expansion. Mark boxes complete only after tests actually pass.


Use `[x]` only for verified working functionality. The codebase must be audited before marking tasks complete.

## Phase 1 — Login, Authentication, Sessions (FIRST)
Cross-tab server guard: game requests carry the server from their entry context. Character reads/saves, equipment mutations and match history reject mismatches after another tab changes servers, without altering either world's data. Database, match-history, client transport tests and TypeScript pass. Compatibility callers without an explicit server still resolve the account's selected world; authoritative competitive simulation remains separate work.
Current implementation (November 3): saved character selection and return destinations are preserved. Empty rosters require creation; the game loads only the selected character and shared vault. Session cookies are opaque, identity-bound and checked at the worker boundary. Trusted activity renews the server deadline; polling does not. The warning appears at 18 minutes; requests expire at 20 minutes and return to sign-in. Logout revokes the shared browser session. Active local matches stop on expiry without fabricated results/rewards. TypeScript, production build, migration application, mounted-client tests, database/session tests and built-worker HTTP checks pass. Hosted provider round-trip and visual browser checks remain pending because local browser access is disabled.
Additional sign-in (November 3): username/email/password registration and login run alongside ChatGPT sign-in. Existing ChatGPT players may link a password to the same account. Passwords are salted PBKDF2 hashes; password sessions use the same 20-minute server idle policy. TypeScript, build, credential/session tests, migrations, and local Worker HTTP checks pass. Email verification, password reset, hosted-provider linking, and visual browser checks remain pending. Deploy migration 0017 before the updated Worker.
Section 1 audit update (November 3): the session gate now strips provider identity from public pages when the app session is absent or expired, preventing the login/newspaper page from presenting a stale signed-in state. The mounted timeout test now checks the actual `/login` redirect. Normal character saves preserve the server-owned creation timestamp, including selected-character saves. Session, credential, account, match-history, database and production-build checks pass. Hosted ChatGPT-provider round-trip, real-browser refresh/reopen, mobile suspend, and live multiplayer-disconnect verification remain outstanding; those unchecked items below are not claimed complete.
Live browser check (November 4): signed-in KINGDRU restored on Emberforge/Explore after refresh; `/home` opened the personal newspaper with Admin left of Sign Out. Character management showed one existing character and two empty slots. Switching to empty Blitz routed directly to character creation with a back-to-server link, and switching back restored the Emberforge roster without reauthentication. This test exposed that re-entering the same character reset the saved destination to Newspaper; the entry flow now retains that character's saved destination. Browser-reopen, real 18/20-minute wait, mobile suspend, and multiplayer-disconnect checks are still pending.
ChatGPT login check (November 4): manually signed out of the live game, selected the saved ChatGPT account on OpenAI's account chooser, completed the provider callback, and returned directly to KINGDRU on Emberforge/Explore with the account save loaded. A fresh second tab also restored the same selection without another login. Re-entering KINGDRU from character management now retained Explore on the published version 76.

- [x] Audit and preserve existing auth provider, accounts and route guards — see AUTH-AUDIT.md (October 27, 2026)
- [x] Implement Login → Authentication → Server Selection → Character Selection → Enter Game — live ChatGPT provider round-trip and server/character entry verified November 4
- [ ] Persist valid authenticated sessions across refresh/browser reopening
- [x] Remember last valid server, character, and game destination
- [x] Restore returning players directly to their game when the authenticated session and selections remain valid
- [x] Show server selection when no valid server is selected
- [x] Show character selection when no valid character is selected
- [ ] Allow Switch Server, Switch Character and manual Logout without unnecessary reauthentication
- [x] Never force Garage as an entry page; it is an in-game destination
- [x] Show inactivity warning at minute 18 with Stay Logged In control — mounted-client and server policy tests
- [ ] End inactive sessions at 20 minutes and require fresh authentication
- [x] Count meaningful click/touch/keyboard/game actions, not passive polling, animations or mouse movement — trusted pointer/key input including the game frame
- [ ] Enforce expiry on the server; handle multiple tabs, mobile suspend/resume and expired-session API requests
- [ ] Validate server and character ownership on every protected request
- [ ] Safely persist completed actions and define active-match disconnect/forfeit handling
- [ ] Test login, refresh, browser reopen, timeout, logout, switching, mobile, multiple tabs and saved progress

## Phase 2 — Garage, Character, Inventory
Mobile Garage pass (November 3): phone-width character overviews now stack the equipped robot, combat stats, and progression/resources at readable size. Tablet and desktop retain the three-column composition. Hosted visual verification remains pending.
Inventory update (November 3): the player backpack now has 30 slots in three rows of ten. Crafting, bank withdrawal and match-loot claims enforce the new limit on the server; older overfilled inventories are moved into the server vault without deleting equipment. Hover shows a preview; tap/click opens one detail dialog with stat comparison and quick Equip/Unequip, while the selected-item inspector retains the other actions. Inventory and database tests, TypeScript and the production build pass. Live desktop verification on November 4 showed KINGDRU's Common Iron Test Visor in the 30-slot grid and the single detail dialog with FOUND and Unequip; phone-width verification remains pending.
Administrator test item (November 4): the Item Management page can grant one idempotent level-1 Common Iron Test Visor to the signed-in administrator's selected character. The server checks administrator status, current server and character, backpack capacity, duplicate IDs and save revision before writing. TypeScript and production build pass. The live KINGDRU/Emberforge character-1 save contains the item (rank 1, rarity Common), confirmed through the Site database reader after the grant.
Character creation now offers the existing Vanguard/Wraith/Bastion frames, Juggernaut/Arcanist/Warden/Stalker archetypes and armor/accent paint. Choices are server-validated; only one level-1 character is created, with no client-supplied progression or equipment. The form retains choices on failure and rejects creation if another tab changed the selected server. Database tests, TypeScript and the production build pass; visual browser verification remains pending.
Class creation update (November 8): the twelve original equipment classes now appear as two rows of six on desktop, with a selected-class detail panel. Class IDs use the established archetypes so starter weapons, class training, and turn-combat techniques stay connected. The five newer class IDs remain valid for existing characters. Automated class, starter-kit, and turn-combat tests plus TypeScript and production build pass; authenticated hosted creation remains to be checked.
Character management (November 3): entering a server opens three explicit roster slots. Players can select an existing character, create in an empty slot, or permanently delete a named character after confirmation. Deletion preserves surviving slots and match history, forfeits unclaimed rewards for the deleted slot, clears the active play selection, and keeps the shared vault even when the roster becomes empty. Database and build tests pass; hosted mobile interaction remains to be visually checked.
An empty roster now routes straight from server entry to character creation. Character management and creation both offer a visible return to server selection so a player can change worlds before creating or entering a robot.
On returning to a server with characters, the saved last-played character is highlighted on the management screen without bypassing the player's choice.
Protected pilot registration and character creation now share the global account controls, with Admin (for authorized users) immediately left of Sign Out. TypeScript and production build pass; interactive browser verification remains unavailable in this environment.
- [x] Server selection leads to character management with Select, Create and Delete — route and database tests
- [ ] Audit existing Garage and finish approved layout
- [ ] Character stats left; level, HP, MP, XP, currencies and resources right
- [ ] Finish item comparison, inventory actions, persistence and mobile usability
- [ ] Keep 3 seasonal character slots separate from 3 Eternal slots

## Phase 3 — Items and Equipment
Equipment origin pass (November 4): Found/Crafted is now visible on every rarity's equipment card, inventory tile, bank row and slot picker, not just Mythic cards. All five rarity-card variants and the 30-slot inventory render pass their tests.
Live Garage follow-up (November 4): ChatGPT sign-in restored KINGDRU on Emberforge; the Common test visor and detail dialog were verified on desktop. The hover card could clip long item details, so the preview now scrolls and remains open while the pointer enters it. Pointer-transition and inventory tests pass; phone-width visual QA remains pending.
Inventory safety follow-up (November 4): selling and permanent discard now require explicit client confirmation and a matching server-side confirmation flag. Unconfirmed forged requests are rejected, and successful discards are recorded in the character activity feed. This preserves the existing equipment/loadout protections and avoids accidental destructive taps on mobile.
- [ ] Rarity Common/Uncommon/Rare/Legendary/Mythic and slot-specific generation
- [ ] Maximum 5 natural affixes; optional sixth only via approved Tempering
- [ ] Maximum 5 Greater Affixes; none on Common; correct tier thresholds and displays
- [ ] Preserve approved Voidreign equipment-card layout, art and content-fit dimensions
- [ ] Equipment origin Crafted/Found, sockets, durability, set display and unique abilities
- [ ] Complete BP rules with regression tests for approved examples

## Phase 4 — Workshop and Gems
Consumable-accounting update: repair kits and energy cells are deducted through revision-checked server actions before recovery is applied. Normal build saves preserve stored stock. Claiming a saved eligible victory replenishes one of each in the existing reward transaction, with the existing cap of 99; the old client-side victory grant was removed. The existing three-of-each starting default and recovery formulas are unchanged. Tests cover forged stock, duplicate requests, empty supply rejection, duplicate reward claims, failed-use recovery and late responses after death/match changes. Combat outcomes themselves remain client-reported until authoritative combat is implemented.
- [ ] Enhancement +0 to +12, costs, odds and database persistence
- [ ] Endowment +0 to +12, +4% stat scaling per success, failure -1
- [ ] Enchanting one eligible affix and Tempering sixth affix
- [ ] Transmutation up to 5 successes, +10% per success, locking failure rules
- [ ] Repair, salvage, crafting and material/currency costs
- [ ] Red Core offense, Blue Matrix defense, Green Circuit utility gems, 10 ranks and sockets

## Phase 5 — Progression and PvE
Progression cap update (November 4): maximum level is now 70 and maximum rebirth is 3. The engine, server schema, roster summaries, Battle Power, Rebirth Chamber, FAQ and navigation use the same centralized caps. On first load, legacy saves above either cap are revision-safely normalized while retaining equipment, currencies, bank, lifetime XP, attributes and match history. Legacy level-140 reward snapshots remain claimable as max-level records.
- [ ] Finalize attributes, resistances, statuses, damage calculation and skill interactions
  - [x] Add five server-validated starting classes built around Strength, Intelligence, Willpower and Dexterity, with legacy character mapping and class-specific starting combat programs
  - [x] Add centralized physical/fire/cold/lightning/poison/shadow damage types plus Vulnerable, Burning, Chilled, Shocked, Poisoned, Corrupted and Staggered definitions, typed damage-over-time, purging and combat multipliers
  - [x] Integrate Shock Burst status application, Repair Pulse healing/status purge, Phase Drive control purge, elemental boss attacks and expanded combat reporting
  - [ ] Add full skill ranks/trees, player elemental builds, Fortify, control resistance/immunity and a complete boss stagger meter
- [x] Level 70, XP, rebirth cap 3 and approved rebirth rewards
- [ ] Finish enemy AI, missions, elites, bosses, drops and anti-duplication checks
  - [x] Persist independent per-character PvE records, win/loss/draw totals, cumulative damage, fastest victory, and kills across all six enemy tiers
  - [x] Add six repeatable per-character tier missions with atomic completion rewards and persistent progress
  - [x] Add Forge Warden, Null Reaper and Storm Colossus elemental/status boss identities while preserving the existing tier phase/barrier engine
  - [x] Add tier-weighted equipment-slot drops, encounter provenance and tier Scrap rewards inside the existing duplicate-safe reward transaction
  - [ ] Add authored mission chains, broader enemy ability libraries and server-authoritative moment-to-moment combat simulation

## Phase 6 — PvP
- [ ] Authoritative competitive combat, damage, match results and rewards
- [ ] Matchmaking, ranked/unranked, stats, tournaments, disconnect rules and rankings
- [ ] Validate all combat outcomes server-side
  - [x] Issue single-use, world/character/mode-bound server encounter authorizations and reject expired, replay-mismatched, cross-world, or replayed result submissions
  - [ ] Move moment-to-moment hit simulation and final winner determination to an authoritative server process before ranked PvP

## Phase 7 — Economy, Banking, Guilds
- [ ] Secure crafting, transactions, shared bank, marketplace and trade
- [ ] Guilds, membership, leadership, ranking and guild-vs-guild
- [ ] Validate ownership, prices and all atomic economy transactions

## Phase 8 — Worlds and Competition
- [x] Exactly three active worlds: Seasonal (eight months, 1× XP/credits), Blitz (five months, 4.5× XP/credits), Eternal (no reset) — updated registry and rollover tests pass; registry-driven public landing-page descriptions implemented; deployment and hosted visual checks pending
- [ ] Seasonal and Blitz rounds with archived individual/guild rankings and resets — active rankings, immutable completed-round seals, and archive browsing work; guild rankings and non-destructive roster reset operations remain pending
- [ ] Persistent Eternal server, characters, economy and guild rankings — permanent characters and current individual Battle Power rankings work; complete economy and guild rankings remain pending
- [ ] Server vs Server and top-25 Global Championship qualification
- [ ] Isolate Eternal data from seasonal reset operations

## Phase 9 — Safety, Admin, Testing, Release
- [ ] Authorization, session security, logs, backups and restoration testing
- [ ] Admin tools, moderation, reliability and concurrency testing
  - [x] Protected player directory, character lookup, private account notes, explicit permissions, and audited note creation/removal
- [ ] Mobile/desktop performance, tutorials, accessibility and polish
- [ ] Comprehensive automated regression tests and final beta validation

## Future — Not started until 2D game complete
- [ ] Hybrid text RPG client
- [ ] 3D MMORPG client

Do not guess unresolved balance values; keep approved mechanics unchanged unless specifically instructed.
## Post-Build Expansion Backlog — IRONCLAD Living World & Legacy (design only; DO NOT implement before core game is finished)

Planning update (November 4, 2026). This is a long-term design backlog appended after the existing phases, NOT a statement that these features are implemented. Preserve existing functionality, verify the complete base game first, then implement these in small independently tested stages. Numeric balance examples are proposals unless expressly approved. These decisions supersede older duration references elsewhere in this checklist: **Seasonal lasts 8 months; Blitz lasts 5 months; Eternal never resets**. The source registry, rollover logic and selection copy have now been updated to eight/five months; hosted deployment and verification remain pending.

### A. Worlds, resets, accounts and community
- [x] Update world registry, timers, UI, tests and archival/reset operations to **Seasonal = 8 months**, **Blitz = 5 months (accelerated 4.5× XP/credits baseline)**, **Eternal = permanent** — registry-driven homepage and rollover behavior verified; deployed November 5.
- [ ] Keep separate worlds for characters, items, credits/gold, resources, banks, guilds, territorial ownership, market books and stock activity; strictly NO cross-server player trading or browsing another world's market.
- [ ] Build a permanent account-level hub *before* world selection: customizable public profile, biography/avatar/banner, featured robot, status posts, activity feed, friends/following, social interactions, guild pages, moderation/privacy/block/report.
- [ ] Global achievement records, historical Hall of Fame, world-firsts, permanent boss-specific titles and selectable cross-world display titles survive resets; do not transfer competitive gear or level progression.
- [ ] Archive season results, guild rankings, major battles, territory history and legendary first-kill records before wipes.

### B. Universal IXC entry and local currency lifecycle
- [ ] Unspent **global IXC** resides in the account wallet indefinitely; on a selected world show total spendable IXC = global unallocated + IXC already bound to that world.
- [ ] When global IXC is spent into a world's economy, it becomes irrevocably **world/round-bound**; recipients (players or NPCs) may circulate it only inside that exact active world/round. No ordinary withdrawal, item trade, IXC trade or market transfer across worlds.
- [ ] Seasonal/Blitz wipe remaining world/round-bound IXC at reset, EXCEPT optional capped end-round recovery back into the global wallet: **Seasonal max 15% of IXC held at season end**, **Blitz max 5% of IXC held at round end**, further reduced by transaction/processing fees (fee schedule not finalized). Recovery is based on the *remaining balance in hand*, NOT cumulative deposits/purchases; do not conflate recovery with cash withdrawals.
- [ ] Eternal-bound IXC persists without seasonal reset. Global IXC is unaffected by resets. Define handling of open orders, escrow, refunds, fractional precision, anti-alt abuse, user disclosures and failure-safe atomic ledger settlement before launch.
- [ ] Consider original proposed direct purchase reference **$2 USD = 1 IXC**, player IXC/gold exchange and bounded system reserves; these require separate legal, payments and economy review before enabling real-money purchases. Currency spent on system items may be retired rather than transferred.
- [ ] Test wealthy-player market flooding, player/NPC liquidity, IXC inflation and end-round recovery economics; do not promise immunity from manipulation or a guaranteed real-money return.

### C. Fixed territory map, districts and ownership
- [ ] Proposed starting map per world: **5 districts**, each comprising **1 major city + 4 smaller towns** = **5 cities, 20 towns, 25 capturable territories**; map size/names remain adjustable.
- [ ] **One powerful NPC guild (Dominion)** owns the entire map at world launch, occupies high guild and individual rankings, farms items, trades, upgrades its forces, and actively strives to remain #1. It can lose, recapture and defend territory fairly.
- [ ] Allow organized multi-player guild sieges AND extremely strong independent players to attempt solo conquest; ownership can belong to a player guild, one solo player, or the Dominion.
- [ ] Support player raids, warehouses, convoys, defenses, scheduled NPC counterattacks and end-of-season server wars.
- [ ] Territory development levels and facility perks (tentative town 10/city 20; not finalized). **Every successful ownership transfer resets that town/city to level 1 and removes constructed upgrades**, preserving geography, legitimate market accounting and recorded history. Protect private player property from arbitrary conquest loss and avoid immediate recapture loops.

### D. Living resource economy, equipment market and city stocks
- [ ] Give each town a distinct resource profile: farming/food, wood, furs, minerals, fuel and other raw goods; **towns do NOT all produce the same resources**. Distribute critical supply across districts and alternatives to avoid one permanent, total monopoly.
- [ ] The four towns supply their central city with needed inputs; **cities depend on town production for profitable manufacturing and sales, while towns depend on cities for refined goods, equipment, energy and essentials**. Each central city has at least one distinctive manufactured good that other cities need.
- [ ] Track real inventory, production, consumption, transport, population/workforce needs as appropriate, upkeep, city/town treasuries and shortages. Require actual inputs to produce outputs; no fictional treasury/stock.
- [ ] Maintain one unified market UI scoped only to the currently selected world, with district/location-specific orders, equipment, resources, crafted items, gold/IXC transactions, and later optional city/guild shares.
- [ ] Dominion NPC traders place *real*, inventory/treasury-backed buy and sell orders, farm and list equipment, convoy resources across cities, and optionally trade local IXC and stocks. Price changes come from actual supply, demand, inventory and completed trades—not fabricated market volume. Prevent wash trading, duplications and unrestricted NPC money printing.
- [ ] City/guild stock prices and distributions, if introduced, use auditable actual operating performance, genuine participants and funded treasuries; review manipulation and premium-currency/legal implications before launch.
- [ ] Develop admin-only accelerated world simulator to stress-test one-player worlds, whale participation, shortages, Dominion solvency, siege destruction, currency supply and resource recovery.

### E. Ten-tier legendary bosses, world disruption and unlock chain
- [ ] Design **10 threat tiers**, with unique boss candidates in each tier; randomly feature a *new/unrepeated* boss in Seasonal each round. Seasonal bosses behave normally: hidden/dormant discoverability, forced Attack/Leave choice, chance to wake, temporary rampage, retreat/dormancy if undefeated.
- [ ] Persist forced encounter choice server-side across refresh, tabs, login and devices; block *in-game* navigation, messaging and chat until resolved. Do not pretend to block outside communication.
- [ ] Beatable under legitimate but extremely rare combinations of discoverable weaknesses, obtainable gear, skill builds and synchronized groups; top tiers may realistically require 5 guilds / ~100 concurrent participants. Test for mathematical beatability without hidden rubber-banding or pay-to-win gates.
- [ ] Bosses first **defeated in Seasonal** join Blitz's unlocked random boss pool. Track **five distinct completed Blitz kills per boss**, cumulative across rounds if needed; the fifth unlocks that boss's dormant **Attack/awakening option in Eternal**. Neither world receives a locked boss prematurely.
- [ ] Eternal retains unlocked boss history; defeating its current boss randomly spawns the next eligible unlocked boss **dormant**, not immediately rampaging. Allow overlapping active catastrophes in later balancing if independently awakened.
- [ ] Awakened bosses may temporarily hamper town/city production, transport and economic performance for a few days; if not killed, they retreat and penalties expire/recover. Never permanently destroy the server economy or block new-player progression.
- [ ] First legendary kills grant extraordinarily rare, participation-verified loot/recognition to the winning players/teams/guilds, plus **2 global IXC to EACH eligible account on that victorious Seasonal server** and a permanent boss-specific account title usable on any world/season. Define once-per-account eligibility, issuance budget, anti-alt controls, and separate first-kill versus repeat rewards before enabling.
- [ ] Preserve provenance: who discovered/woke/killed the boss, the world and season, contributing guilds, strategies where appropriate, unlock milestones, public achievements and world chronicle.

### G. Business Investment System — FUTURE MODULE (planning only; not authorized for implementation)

**Purpose:** Give players an alternative progression path through ownership and operation of businesses that produce passive in-game income. This is a future economy feature, not part of current core implementation.

- [ ] Business ownership and acquisition: clubs, warehouses, casinos (fictional in-game gambling only), transport companies, and front businesses; maintain real world-scoped ownership records and purchase costs.
- [ ] Business upgrades: expandable levels, capacity, equipment, productivity, operating efficiency, and maintenance.
- [ ] Employees: hiring, staffing limits, wages, skill levels, morale/availability and operating effects.
- [ ] Revenue generation: periodic, server-authoritative business income based on actual business state, expenses and economic demand; no unlimited/offline catch-up currency creation.
- [ ] Security: guards, alarms and defenses that mitigate future raids, robberies and sabotage, without guaranteeing immunity.
- [ ] Expenses and risk: wages, upkeep, taxes or fees, theft losses, downtime, supply costs and diminishing returns where balanced.
- [ ] Economy integration: interact with player crafting, resource supply, marketplace trading and future territory systems without bypassing existing currency sinks.
- [ ] Future Law Enforcement interaction: front businesses and illegal operations may influence crime level, heat, territory visibility, corruption and asset seizure **only once that separate module is approved and implemented**.
- [ ] Seasonal/Blitz rounds: define business asset and income resets consistently with world resets; Eternal ownership persists subject to regular costs and risks.
- [ ] World isolation: businesses, income and staff are owned within one world; no cross-server income leakage.
- [ ] Player UI: business portfolio showing ownership, upgrades, employees, security, operating costs, net profit and next settlement.
- [ ] Abuse prevention: atomic purchase and payout ledger, unique settlement IDs, time-bounded accrual, no double claims, no negative balances, no generated unearned profits.
- [ ] Balance design later: purchase prices, staff costs, upgrade curves, passive-income rates, settlement cadence, business caps, failure rates and security effects remain **TBD**.
- [ ] Tests required before release: duplicate income prevention, offline passage, world rollover, employee wages, upgrades, ownership transfers, economic sinks and competing operations.

**Current ordering:** The November 23 beta-first directive governs: stabilize the playable core, simplify navigation, verify the Forge, test and release beta; only then develop economy foundations, autonomous agency NPCs, Law Enforcement and Business Investment. These future modules must not delay beta.

### F. Delivery order and boundaries
- [ ] AFTER the existing core checklist is built, validated and stable, first implement account identity and transaction/world isolation foundations; next guild/Dominion and fixed territories; then town/city supply chains and market simulation; then IXC economy and season-end recovery; then boss chain, world events, social/legacy displays and advanced wars.
- [ ] Keep deep economic rules, city upgrade caps, stock mechanics, boss numerical BP, IXC fees, event probabilities and rewards that aren't explicitly settled as **design proposals**, not automatically approved production values.
- [ ] Every expansion needs migrations, server-authoritative checks, anti-cheat/anti-duplication, concurrency tests, economic simulations, UX/mobile QA, and publicly understandable rules before release.
# Public Hall of Fame — 2026-11-04

- [x] Guest-accessible `/hall-of-fame` route with Seasonal, Blitz, and Eternal tabs.
- [x] Dedicated public `/api/hall-of-fame` response with no account/private-save fields.
- [x] Canonical server-controlled Battle Power projection, deterministic ordering, Top 500 pagination, and name search.
- [x] Persistent opaque character identity; deletion and slot reuse cannot inherit ranking identity.
- [x] Automatic synchronization for save, equipment, progression, creation, deletion, and legacy-load paths.
- [x] Repeatable administrator backfill endpoint with bounded batches and revision checks.
- [x] Protected Hall of Fame operations page with projection coverage, per-world status, pause-safe batched reconciliation, and a direct public-ranking link.
- [x] Public and logged-in Hall of Fame navigation.
- [x] Shared session-aware public navigation across the index, login, signup, recovery, Hall, Actives, and robot profiles; authenticated players keep Enter Arena, permission-gated Admin, and Sign Out access without reauthentication.
- [x] Extend the shared header through server and character selection, the personal newspaper, game districts, and administration. Keep the game frame mounted during primary district navigation, with route highlighting and browser history synchronized.
- [x] Safe guest-accessible public robot profiles linked from ranked character names; the server resolves only the matched save and returns an explicit allowlist of deterministic world rank, canonical Battle Power components, equipped items, server-derived combat statistics, allocated attributes, and selected combat abilities.
- [x] Seven digit public pilot cell numbers are stable across that account's characters; internal authentication and save keys remain private. Migration 0028 backfills existing accounts and both registration paths allocate new numbers.
- [x] Automated Hall of Fame security/ranking regression coverage.
- [x] Deploy migration `0021_skinny_speed_demon.sql` — live public API verified on Site version 89.
- [ ] Run the authenticated production backfill to completion; active players self-index when their saves next load.
- [x] Add read-only completed-round archive browsing for preserved Seasonal and Blitz world IDs.
- [x] Seal the final ranking projection and entry count atomically when a Seasonal or Blitz round rolls over; sealed worlds are excluded from later backfills.
- [x] Deploy migration `0022_thankful_clint_barton.sql` for immutable completed-round seals — live public API verified on Site version 94.

## Public Game Information — 2026-11-04

- [x] Present the public entry as a full-bleed robot hero with translucent game-introduction panel, dedicated credential/ChatGPT access card, public navigation, live world context, and the existing footer/content sections.
- [x] Explain robot building, five equipment rarities, upgrades, PvE, future PvP, and the live Hall of Fame with explicit feature-status labels.
- [x] Present guilds, alliances, rivalries, guild warfare, and guild rankings as planned development rather than playable systems.
- [x] Render Seasonal, Blitz, and Eternal competition details from the active world registry.
- [x] Explain non-destructive competitive rounds and distinguish live current rankings from planned historical archives.
- [x] Link guests to the working Hall of Fame, login, and registration routes.
- [x] Keep `/login` visually continuous with the public index hero, navigation, robot backdrop, responsive access card, and registration action while preserving both sign-in providers.
- [x] Replace the lower homepage marketing sections with one hero: three registry-driven world cycle cards in a row, the robot introduction, guest Hall of Fame access, and account login. Retain registration in the shared public navigation.
- [x] Fit the complete guest homepage hero and login panel in common desktop viewports (1024×768, 1280×720, and 1465×720) by sizing the heading, panels, and spacing to the available height. Keep the mobile form and links at readable sizes.
- [x] Add the public `ACTIVES` destination backed by the five-minute presence window; expose only callsign and active-world identity, never account IDs or authentication data.
- [x] Add responsive two/three-column desktop layouts and stacked mobile layouts without changing game interfaces.
- [x] Complete local and published desktop/390px phone-width visual verification; live version 112 preserves the responsive login, navigation, world status and public content flow.

## Centralized Administration — 2026-11-05

- [x] Add an owner-only, audited one-time KINGDRU Mythic weapon grant. The grant preserves existing equipment, checks the 30-item backpack cap and save revision, and fixes normal attack damage at 15,000 before critical effects and defenses.
- [ ] Execute the KINGDRU Mythic grant while signed in as the owner and verify the item in the live Garage; deploying the grant alone does not modify the live character save.

- [x] Protected User Management directory with bounded lookup by account ID, callsign, username, or projected character name.
- [x] Read-only account overview shows selected world, save count, registration/presence timestamps, and projected characters without emails, password material, sessions, IP data, or raw saves.
- [x] Projected characters link to their safe public robot records; missing Hall reconciliation is disclosed instead of presenting incomplete data as authoritative.
- [x] Protected player-activity viewer with bounded account/event search plus category and active-world filters; system-event storage remains explicitly planned.
- [x] Central administrative audit schema and protected viewer; existing server-setting, announcement, and controlled test-item operations record operator, action, target, world, summary, and time without request payloads or authentication secrets. Migration `0023_dizzy_mister_fear.sql` deployed and live table verified on Site version 103.
- [x] Explicit server-side administration permissions protect each current module and mutation. The established `ADMIN_USER_IDS` allowlist is treated as Owner with all current permissions; lower staff roles remain disabled until their exact grants and assignment authority are approved.
- [x] Administration sidebar distinguishes working destinations from planned modules; unfinished staff, moderation, economy, enemy, shop, and system-log controls are non-interactive and visibly labeled instead of linking to empty anchors.
- [ ] Add audited moderation actions, account notes, suspension, and bans after explicit permissions and audit-log storage are implemented.
