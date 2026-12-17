# Elemental Pantheon, Ascension & War of the Ten Thrones
**Status: POST-BETA DESIGN ONLY — NOT IMPLEMENTED.** This document records the owner's November 23, 2026 design decisions. It is not authorization to delay the playable beta, deploy unfinished mechanics, run migrations, sell an item, or invent unresolved probabilities.

## Core vision and invariant rules
- Ten elemental realms: **Light, Dark, Death, Fire, Ice, Lightning/Electric, Water, Earth, Wind, Poison**. Every realm has its own identity, guardian, eight ascension ranks, rank-up bonuses/passives, legendary NPC supreme challenge, and **exactly one player-held god throne per active world** (or an NPC-held/vacant throne before first conquest). Seasonal, Blitz and Eternal have **independent** thrones.
- **One character = one active elemental/ascended identity, never multiple simultaneous elements, gods, or elemental thrones.** Elemental identity does not replace ordinary race/class/alignment/specialization. It adds a separate, additional layer of rank perks and weaknesses while retaining base racial perks.
- **A player cannot claim another element's throne.** A Poison conqueror cannot challenge to become Fire God; a Fire conqueror cannot become Poison God. Same-element rivalry only for elemental throne ownership.
- **Godhood is not a synonym for maximum ascension rank.** Reach ascension Rank VIII, then **optionally** challenge the corresponding legendary god NPC in a near-impossible but honestly beatable battle. **Lose that NPC challenge -> reset ascended rank to Rank I**, removing rank II–VIII bonuses until re-earned, without deleting base race, class, normal class-promotion progress, level, or inventory. The player must be warned and affirmatively opt in. **Win -> permanent conquest record/elemental lock and entitlement to take/compete for the matching throne.**
- **Permanent element lock begins when the player defeats their god's legendary NPC.** After that, ordinary gameplay cannot change the conquered element. Losing one's throne does **not** remove the elemental lock, Legendary Conqueror achievement, or earned ascension rank.
- God titles and their **exclusive position perks are transferable**. Qualified previous gods and other players who previously conquered that same realm NPC can challenge the current player ruler **by PvP**. The winning eligible challenger takes that exact realm's throne and ruler-only perks; the defeated titleholder becomes a former ruler but retains rank VIII, conqueror status, character identity, and normal progress. Losing throne PvP does **not** by itself reset rank to I; that punitive reset applies to a lost **legendary NPC challenge**.
- Ten current elemental god titleholders can compete **cross-element only for the separate Supreme Ruler of All Realms** position. Defeating another element's god in this supreme competition **never transfers** the opponent's elemental throne or changes either player's elemental identity. **One Supreme Ruler per world**, and that player remains holder of their original elemental god throne. Loss of underlying elemental throne also forfeits Supreme Ruler status.
- A future **real-money / IXC premium Elemental Rebirth or Reset item** *may* allow character element reset/change despite the permanent lock. This is a proposed exception, not an approved product, price, entitlement, or release feature. A reset must revoke old realm PvP eligibility/conqueror entitlement, throne and supreme office, and prior element bonuses; it must not grant another godhood, rank VIII, or new elemental throne for money. Fairness/accessibility and monetization policy require separate approval.

## Origins: rare death-realm encounter
- For the three original death-triggered realms, **eligible combat death** has a proposed **2% transport chance overall**; otherwise **98% normal respawn**. Upon transport, the **server randomly assigns Heaven, Hell, or Underworld**. The player **cannot choose or reroll the destination**. Equal one-third assignment is a working proposal, not an immutable balancing value.
- The assigned gate leads to a difficult initial encounter against its realm's guardian: **God/Divine Creator -> Angel (Light)**, **Devil/Infernal Sovereign -> Demon (Dark)**, **Death/Grim Reaper -> Undead (Death)**. The target encounter victory rate is about **3% through combat difficulty**, not a forced 97% loss roll. Defeat produces normal respawn and no ascension reward. Victory grants the realm's **fixed** ascended identity: **no reward or realm selection**.
- If the 2%, equal realm weights, and observed 3% victory rate hold, each specific race unlock averages ~0.02% (1/5000) per eligible death, any of the three ~0.06% (1/1667). These are illustrative probabilistic expectations, not deterministic guarantees.
- A previously discussed **Necromancer hidden-class** feature is separate. The Underworld win's fixed core ascension award is **Undead**, not a player choice between Undead and Necromancer. Design any additional class-unlock quest separately.
- The **seven other elemental realms' initial access method is NOT decided**. Do not silently add them to the original three-way death roll or allow free destination choice. Proposed rare elemental encounter/discovery quests require owner approval.
- Rare realm encounter and the later Rank VIII legendary NPC **throne challenge are different fights**. The initial realm encounter earns ascension; the second risks ranks for godhood.
- Death/Underworld aligns with the Death element and Undead ascension, distinct from generic Dark/Demon alignment. Maintain separate damage/resistance semantics.

## Ten realms, god NPC names, identities (WORKING / NOT trademark-cleared)
These are proposed creative names, not legally cleared unique names. Player winners inherit a **title and throne**, never the NPC's personal identity.

| Element | Proposed legendary NPC | Divine title | Proposed realm | Combat identity |
|---|---|---|---|---|
| Light | Aurelion | God of Light / Eternal Radiance | Celestia | Heals, Light bursts, shields |
| Dark | Malverath | God of Darkness / Abyssal Sovereign | Nocthar | Shadow, curse, siphon |
| Death | Morthane | God of Death / Eternal Reaper | Nethervale | Soul harvest, execution, resilience |
| Fire | Vaelthar | God of Fire / Infernal Flame | Pyroth | Burns, ramping burst |
| Ice | Iskaveth | God of Ice / Frozen Sovereign | Glaciera | Freeze, slow, barriers |
| Lightning | Thundrakar | God of Lightning / Stormbringer | Voltraxis | Shock, chain hits, speed |
| Water | Nerathis | God of Water / Tidal Monarch | Abyssara | Recovery, adaptation, pressure |
| Earth | Tharogun | God of Earth / Mountain Father | Terragor | Armor, stagger, retaliation |
| Wind | Zephyrian | God of Wind / Sky Sovereign | Aetheris | Evasion, rapid attacks |
| Poison | Vexmora | God of Poison / Plague Sovereign | Venmora | DOT, healing suppression, corrosion |

**Naming/legal note:** "War of the Ten Thrones" is a *working expansion name*. "War of Elements" has appeared as an existing commercial game title. Neither this expansion name nor the NPC/realm names has undergone comprehensive trademark clearance; perform USPTO/common-law/international game-title reviews before using commercially.

## Eight ascension ranks: independent of standard class progression
- Each of ten elements has **Rank I–VIII**, with **additional bonuses and passives as rank increases**; they stack with normal race benefits (and disadvantages), class skills, specialization, equipment, and the **separate eight class evolution ranks**. Do not confuse class ranks, character level, rebirth and ascension ranks.
- Element-specific rank names, numerical coefficients, quests, cooldowns, and unlock thresholds remain **proposals** pending balancing; create configurable definitions rather than hardcoded lore.
- Working generic milestones:
  I Awakened — first passive;
  II Disciple — resistance;
  III Adept — elemental technique;
  IV Champion — damage/utility bonus;
  V Lord — additional passive;
  VI Sovereign — major technique;
  VII Ascendant — high-tier aura;
  VIII Divine Candidate — final rank, access to the **optional** legendary NPC challenge.
- Earning Rank VIII alone never grants NPC-conqueror status or throne perks. The legend challenge NPC should be very difficult with mechanics/counters/telegraphs and no scripted unwinnable roll; proposed *under-1% initial victory rate* is only a balancing hypothesis, not a commitment.
- Failing the NPC challenge returns to Rank I and removes/relocks all bonuses and progress gated above I, requiring re-progression. It **does not** transfer a throne, change element, delete original race, delete normal items, or reset standard class ranks. Design challenge persistence, reconnect and failure adjudication explicitly to avoid accidental losses.

## Proposed *ruler-only* powers and perks (NOT final balance)
Bonuses listed here are **concept targets** applying **only while owning the corresponding throne**, in addition to earned ascension rank benefits. Percentages/cooldowns/global caps need gameplay testing and owner approval. Each ruler has an exclusive passive, defensive technique, ultimate and nameplate/visual/HOF distinction.

| God | Proposed ruler bonus values | Passive | Defense | Ultimate |
|---|---|---|---|---|
| Light | +15% Light dmg, +12% healing, +10% Light resist | Divine Grace: once per battle avert fatal hit, restore 25% HP | Celestial Aegis: shield ~20% max HP | Judgment of Heaven: Light burst with partial heal |
| Dark | +15% Dark dmg, +10% lifesteal effectiveness, +10% Dark resist | Shadow Dominion: chance to weaken enemy output | Veil of Night: temporary evasion/reduction | Eternal Eclipse: Dark burst and temporary heal suppression |
| Death | +15% necrotic dmg, +10% DOT resist, +10% soul drain effectiveness | Soul Collector: capped charges from enemy defeats | Death's Embrace: low-HP reduction | Final Reaping: high low-HP damage, not unavoidable player instant-kill |
| Fire | +18% Fire dmg, +15% burn dmg, +12% Fire resist | Living Inferno: capped Heat buildup | Molten Armor: reflected Fire | Cataclysm: eruption and burn |
| Ice | +15% Ice dmg, +15% slow-effect strength, +12% Ice resist | Frozen Dominion: stacking capped speed slow | Glacial Shell: temporary mitigation | Absolute Zero: Ice burst/control with PvP/boss duration limits |
| Lightning | +15% Electric dmg, +10% attack speed, +12% Electric resist | Static Overload: charged shock procs | Storm Reflex: evade/counter | Wrath of the Storm: sequential strikes |
| Water | +15% Water dmg, +12% HP recovery effectiveness, +10% DOT resist | Eternal Tide: periodic missing-HP heal | Flowing Form: mitigate next major hit | Abyssal Deluge: Water burst/debuff |
| Earth | +18% armor effectiveness, +12% Earth dmg, +12% physical resistance | Unbreakable Mountain: capped defense stacking | Stone Fortress: temporary physical mitigation | Worldbreaker: Earth burst/stagger |
| Wind | +15% Wind dmg, +12% evasion effectiveness, +10% attack speed | Eye of the Storm: damage after successful dodge | Tempest Veil: evasion/accuracy disruption | Thousand Cuts: multiple hits with crit checks |
| Poison | +18% Poison dmg, +15% poison duration effectiveness, +12% Poison resist | Virulent Infection: amplified/spreading stacks | Toxic Reprisal: poison counter | Plague of Ages: DOT, temporary healing and armor reduction |

God status is the **highest authority within that element** and adds exclusive powers, but should not imply unbeatable actual Battle Power. Keep genuine BP/rankings separate from ceremonial precedence. Balance additive/multiplicative stacks, damage reduction caps, invulnerability loops, sustain, evasion, and DOT in PvP.

## Conquest, inheritance and realm-specific competition
1. A Rank VIII challenger explicitly opts into **their own** realm's legendary NPC challenge after a severe warning about Rank I reset. Confirm server-side player, realm, rank, challenge state and no conflicting instance.
2. NPC win records realm-specific **Legendary Conqueror** status, locks the character to the element, and awards eligibility for that throne. If NPC/vacant-controlled, claiming throne is possible. If a player holds the throne, resolve claim through an approved throne challenge to that player; **do not overwrite an existing player owner just because the NPC was defeated**.
3. Former godholders and other realm-matching Rank VIII Legendary Conquerors may challenge current **same-element player titleholder**. On valid PvP victory, transfer that realm's **one** title and position perks atomically; former ruler retains rank VIII/conquest mark but loses title perks. On PvP loss, no NPC penalty is applied unless separately approved.
4. No **cross-element throne swaps**. Fire vs Poison may happen in Pantheon competition only, and does not grant access to the opponent's Fire/Poison throne. One person cannot concurrently own multiple elemental thrones.
5. Only the current god for each element is eligible for the **Supreme Pantheon War**; ten gods compete for **one Supreme Ruler per world**, above but not replacing their element. Proposed supreme perks: +10% overall damage, +8% damage reduction, +10% all-element resistance, adaptive defense, element-aligned Supreme Judgment, exclusive presentation. These are unapproved illustrative numbers; contest-specific normalizations must keep the throne winnable.
6. Winning Supreme Ruler title never changes the winner's element. A losing god keeps their elemental throne unless challenged **within their own realm**. A Supreme Ruler who loses their own elemental throne immediately loses supreme title/perks and creates a vacancy/contestation event.
7. Keep titleholder, ascension progress, conqueror flags, historical wins, challenge records and Supreme title state independent. Preserve previous ruler history, reign time, HOF, world isolation, Seasonal/Blitz resets and Eternal continuity.

## Competition safeguards and owner decisions still open
- Make high-stakes encounters and PvP **server-authoritative**, rejoin-safe and **idempotent** (save selected realm, fight snapshot, challenge winner, title transfer, rank loss once). Never reroll on refresh, double-grant rewards, or accept client claims of victory.
- Introduce challenge locks, cooldowns, queued/eligible challenges, sane inactivity and defender-autoplay rules, anti-collusion and multi-account protections; exact timings are **not yet approved**.
- Exact **PvP outcome penalty** beyond title retention/loss is undecided; do not silently apply Rank I reset to throne PvP.
- How NPC gods are represented **after** player conquest, and whether they can challenge holders directly, needs confirmation. Previous discussion includes "previous god" potentially referring to a **previous player titleholder or original NPC**. Both should remain possible in lore; do not silently deploy an autonomous NPC dethroning mechanic.
- Whether a never-conquering Rank VIII challenger may attempt NPC while current player holds throne, post-win qualification sequence, precise scheduling/defense rules and draw/time-out resolution require final specification.
- Need meaningful population for 10 thrones per world; NPC guards preserve access on low-population worlds.
- Define **one active ascension** across the original Angel/Demon/Undead and additional elemental identities; eligibility and pre-conquest change rules are yet to be determined. **Post-conquest lock is mandatory**.
- Define whether element reset item is ever offered, whether there is a nonpay access path, price, reset effect on legacy saved characters, and enforce non-pay-to-win fairness with the owner before building.
- Plan migrations carefully: versioned saves, backfills, skill/equipment compatibility, Battle Power derivation, HOF, seasonal archival, rollovers and rollback/undo of failed atomic transactions.

## Implementation roadmap — after shipped, verified beta
- [ ] Owner sign-off on names, elemental access paths, rank progression, all odds, penalties, and premium reset policy.
- [ ] Stable IDs, definitions/config for realm, ascension, ranks, unlocks, perks and separate title/conqueror ownership.
- [ ] Server-owned rare death transport, forced-random realm selection, guardian challenge, no rerolls.
- [ ] Separate discovery/unlock specifications for seven additional elements.
- [ ] Eight-rank progression and element-typed skills/resistances, UI, quests, save migrations and tests.
- [ ] Optional legendary NPC challenge, warning, fairness analysis and durable Rank I failure reset.
- [ ] Persistent realm-specific conquest/lock eligibility; premium exception only if separately approved.
- [ ] Atomic 1-per-element throne transfers and same-element player challenge PvP.
- [ ] Cross-element ten-god Supreme Pantheon competition, independent Supreme title and perks.
- [ ] HOF/realm history, seasonal resets, abuse prevention, telemetrics and long-run balance tests.
- [ ] Authenticated desktop/mobile end-to-end tests, rollout flags, beta safety, no hidden automatic activation.

**Priority protection:** Nothing above supersedes `MASTER-CHECKLIST.md`'s active playable-beta priorities. No systems described here are claimed implemented, tested or deployed.
