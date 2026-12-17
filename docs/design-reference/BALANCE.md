# IRONCLAD balance baseline — 26 October 2026

The user approved Diablo IV as a template adapted to this robot arena. The current progression ceiling is level 140 with up to 5 Conquer-inspired rebirths. These are an initial playable balance baseline, not a claim to duplicate either game's complete formulas. Existing rolled item values are preserved.

## Sources and adaptation

- [Blizzard 3.2 patch notes](https://news.blizzard.com/en-gb/article/24295395/diablo-iv-patch-notes): 3.2.3 released October 14, 2026. The October 28 entry is future-dated and was not used.
- [Diablo IV systems changes](https://news.blizzard.com/en-us/article/24243142/sanctuary-ignites-with-itemization-systems-changes): layered armor/resistance and toughness informed defense presentation; instant repair kit amount uses the 35% life potion template.
- XP numeric template: the first 69 `nDeltaXP` values in [ExperienceTable.gam.json](https://github.com/DiabloTools/d4data/blob/76b722a340d22001171b4cfb0fc39e8efa761654/json/base/meta/GameBalance/ExperienceTable.gam.json), a community extraction of game data, build 3.2.3.73883. Hex strings were decoded into integers. These are level-to-level costs, not cumulative totals.
- [Conquer rebirth guide](https://conquista.99.com/guide/reborn/advantages.shtml): level-15 restart inspired our reset. The rebirth cap and bonuses below are IRONCLAD-specific, not Conquer's standard system.

## XP and rebirth

- New characters start at level 1; existing character levels remain intact.
- Level cap 140. Cost at levels 1–69 follows the pinned numeric template; costs for levels 70–139 grow at 6% per level from the level-69 cost. Level 140 has no next-level cost. Overflow advances multiple levels; excess current-cycle XP at cap is discarded, lifetime earned XP remains recorded.
- Rebirth requires level 140 and fewer than 5 rebirths. Reset to level 15, current XP 0, new cycle ID. Lifetime XP, allocated attributes, skills, appearance, gear, gem sockets, upgrades, loadouts, credits and shared bank are retained.
- Each rebirth adds 1% life and damage additively within the rebirth layer and 5 permanent BP. At the 5-rebirth cap: +5% life/damage and +25 BP. Level power resets and must be rebuilt.
- Level life/damage multiplier: `1 + (level - 1) × 0.004`. Rebirth multiplier: `1 + rebirth × 0.01`. Multiply these with existing gear/attribute/passive calculations, then round once.

## Encounter rewards

Only wins in NPC encounters, hunts, gauntlets and reactor control award rewards. Training, friendly PvP and Battle Royale currently grant no XP/credits. Legacy match records without a character progression snapshot may award an item, but cannot mint progression rewards.

XP fraction is `0.20 - 0.12 × (level - 1) / 139` of the captured level's next-level cost, multiplied by enemy tier and difficulty. Credits: `(30 + level × 8) × tier × difficulty`. Rookie/veteran/elite difficulty multipliers: 1/1.1/1.25. No XP at level cap. Gauntlets use boss rewards. Values round to integers.

| Enemy tier | XP multiplier | Credit multiplier | Common / Uncommon / Rare / Legendary / Mythic % |
|---|---:|---:|---|
| Regular | 1 | 1 | 45 / 30 / 20 / 4.9 / 0.1 |
| Elite | 1.25 | 1.5 | 20 / 30 / 38 / 11.75 / 0.25 |
| Enhanced | 1.5 | 2 | 10 / 25 / 45 / 19.5 / 0.5 |
| Boss | 2 | 3 | 0 / 10 / 54 / 35 / 1 |
| Uber | 3 | 5 | 0 / 0 / 38 / 60 / 2 |
| World | 4 | 8 | 0 / 0 / 27 / 70 / 3 |

One equipment item per successful claim. Character, level, rebirth count and cycle snapshot are taken from the database when the match is recorded. Claims require the same account, server, character and rebirth cycle. A D1 transaction updates receipt, inventory/credits/XP and match claim timestamp together. Unique receipt plus optimistic save revision prevents double claims. Full inventory rejects the whole claim; free a slot and retry. Regular save requests preserve server-owned progression.

**Current limit:** PvE combat results require a single-use, world/character/mode-bound server authorization and matching replay timing, but moment-to-moment combat still runs in the browser. Ranked PvP requires server-owned simulation before competitive release.

## Starting combat platform

These are the existing live starting values, now centralized in `IroncladItems.combatBase`. This refactor does not reroll equipment or change saved-character balance.

- Starting attributes: 10 Strength, 10 Intelligence, 10 Willpower and 10 Dexterity.
- Core baseline: 100 energy, 20 energy regeneration per second before Willpower, 100 armor before Strength, 5% critical chance, 150% critical damage and 3% Overpower chance.
- Strength adds 4 armor per point. Intelligence adds 4 resistance rating per point. Willpower adds 0.2 energy regeneration, 1% healing and 2% Overpower bonus per point. Dexterity adds 0.2% critical chance and 0.15% dodge per point.
- Vanguard / Wraith / Bastion chassis contribute 1,200 / 850 / 1,750 life and 185 / 230 / 145 movement speed before head and drive modifiers.
- Sentinel head adds 100 life; Cyclops adds 12% projectile speed; Crown reduces attack interval by 10%.
- Biped / Thrusters / Tracks add 100 / 0 / 300 life and apply 1.0x / 1.2x / 0.85x chassis movement.
- Pulse Cannon / Rail Driver / Scattergun start at 130 / 320 / 90 damage per projectile, 0.22s / 0.65s / 0.66s attack intervals and 8 / 22 / 24 energy per attack. Scattergun fires five projectiles.

## Starting classes

New characters use the standard Vanguard creation frame and choose one of five classes. The class fixes the main attribute and starting passive/active program; equipment and paint remain customizable after creation. Existing characters retain their saved frame and map to a compatible class from their legacy main attribute.

| Class | Main stat | Role | Starting passive | Starting skill |
|---|---|---|---|---|
| Juggernaut | Strength | Front-line defense | Reactive Armor | Shock Burst |
| Ravager | Strength | Heavy assault | Assault Calibration | Phase Drive |
| Arcanist | Intelligence | Energy offense | Assault Calibration | Shock Burst |
| Warden | Willpower | Sustain | Reactive Armor | Repair Pulse |
| Stalker | Dexterity | Mobile precision | Evasion Matrix | Phase Drive |

These are starting identities, not separate damage formulas. All five continue to use the canonical attribute, equipment, defense and Battle Power engines.

## PvE missions, bosses and encounter drops

Each enemy tier has a repeatable character-scoped mission. Regular requires three wins; Elite and Enhanced require two; Boss, Uber and World require one. Completing the current mission resets its progress, increments its completion count and applies a 1.25x XP/credit completion bonus inside the existing atomic reward claim.

Boss identities are Forge Warden (fire/burning), Null Reaper (shadow/corrupted) and Storm Colossus (lightning/shocked). Regular through World reward claims use tier-weighted equipment-slot tables and award 1/2/4/8/15/25 shared Scrap respectively. Rarity continues to use the existing tier rarity table above. Match ownership, world, character, rebirth cycle, inventory capacity, receipt uniqueness and optimistic revision are validated before the save, reward receipt and claim timestamp commit.

## Combat defense

- Armor reduces all currently implemented incoming damage types: `min(85%, armor / (armor + 600 + level × 10))`.
- Physical, fire, cold, lightning, poison and shadow resistance rating: equipped type rating + Intelligence × 4 + legacy all-resistance × 1000.
- Per-type resistance: `min(70%, rating / (rating + 500 + level × 5))`.
- Combined reduction: `1 - (1 - armor reduction) × (1 - type resistance) × (1 - other reduction)`; other reduction capped at 75%.
- Toughness is life divided by remaining damage fraction for the least-protected damage type. This is an estimate before dodge, criticals and enemy power, not extra HP.
- Existing physical and lightning combat paths use these values. The other elemental ratings are displayed for future attack types. No new elemental weapons are claimed as complete.
- Critical chance cap 75%; dodge cap 50%. Existing crit base multiplier 150%, 3% Overpower, attack cadence, skills and passive formulas remain.
- Repair kits restore 35% maximum life before healing modifiers, capped at maximum HP. Existing supply inventory rules remain.

Workshop probabilities, gem stat curves and material costs, full randomized affix pools, set drops and vendor pricing remain pending. This pass does not enable those incomplete economy systems or regenerate saved equipment.

## Combat-affix expansion

New drops now select five distinct, slot-eligible affixes without replacement. These 18 additional affixes use IRONCLAD starter ranges, authorized by the user's request for an adapted balance baseline. They are not copied Diablo IV roll ranges. Existing items and original card ranges are unchanged. Endowment and Transmutation apply through the existing affix-value function. No new GA, Tempering or economy odds are enabled in this pass.

| Affix | Range per item | Eligible slots |
|---|---|---|
| Armor | 30–90 | Chest, shoulders, legs, head |
| Attack Damage | 5–15 | Weapon, arms, hands |
| Critical Strike Chance | 1–3% | Head, hands, utility |
| Attack Speed | 3–7% | Weapon, arms, hands |
| Dodge Chance | 1–3% | Drive, legs, utility |
| Block Chance | 3–8% | Chest, shoulders, arms |
| Cooldown Reduction | 2–5% | Head, reactor, utility |
| Maximum Energy | 5–15 | Head, reactor, utility |
| Energy Cost Reduction | 3–7% | Weapon, hands, reactor |
| Energy Generation | 4–10% | Reactor, utility |
| Life on Hit | 2–8 | Weapon, hands |
| Life on Kill | 30–90 | Weapon, reactor, utility |
| Thorns | 5–18 | Chest, shoulders, legs |
| Lucky Hit Bonus | 3–8% | Head, hands, utility |
| Vulnerable Damage Bonus | 3–8% | Weapon, arms, utility |
| Physical Resistance | 20–80 rating | Chest, shoulders, legs, drive |
| Movement Speed | 3–8 | Legs, drive |
| Healing Bonus | 3–8% | Chest, reactor, utility |

Block chance caps at 50% and a block reduces damage remaining after shields by 35%. Cooldown and energy cost reduction cap at 50%; energy cost never falls below 1. Maximum energy is rounded once after affixes. Lucky Hit bonus caps at 100% and multiplies the base 10% Lucky Repair/eligible Void Dominion chance; for example, +8% gives 10.8%, not 18%. Vulnerable damage is the existing 120% multiplier plus the equipment bonus in percentage points.

Life on Hit/Kill heals only on hits that deal HP damage, is multiplied by healing bonus, and cannot resurrect dead attackers. Already dead targets cannot be hit repeatedly for healing. Thorns reflects flat damage reduced by the attacker's physical defense; reflection does not recursively trigger thorns or healing. Weapon hits in solo, friendly multiplayer and Battle Royale share these stats. BR retains its existing global deployment/combat damage scaling. Active skills consume their existing cooldown rules; healing/utility skills do not count as weapon hits for Lucky Repair.


## Rarity baseline v1
Diablo-inspired adaptation, not an exact copy of current Diablo IV itemization.
Natural affixes: Common 0, Uncommon 1, Rare 2, Legendary 3, Mythic 5.
The historical Diablo IV Season 4 Rare/Legendary 2/3-affix template is documented at
https://news.blizzard.com/en-gb/article/24077223/galvanize-your-legend-in-season-4-loot-reborn.
The remaining tiers and numerical budgets are IRONCLAD balancing choices.
Original card maxima anchor affixes. Rarity multipliers are 0, 10–14%, 22–30%,
46–60%, and 100% of those anchors. GA increases a row by 50%; even a lower
tier's maximum GA remains below the next tier's minimum matching affix at
equal Endowment/Transmutation. Base component multipliers are 1–1.05,
1.10–1.15, 1.25–1.30, 1.45–1.50, and 1.70.
Comparisons assume the same component model and upgrade state; different
stats, weapon models, sockets, unique abilities and builds are not interchangeable.
Only Mythic has five natural rows and can qualify for the sixth Tempering row.
GA generation odds, workshop odds/costs and intermediate gem bonuses stay pending.
Existing equipment and bank items receive a deterministic, revision-checked
database migration on load. IDs/upgrades remain, original base/affix data is
archived in balanceOriginal, and balanceVersion prevents refresh rerolls.
Tests: test-rarity-baseline.mjs, test-combat-affixes.mjs, test-database.mjs.


## Salvage and materials v1
Custom IRONCLAD starting economy: Common/Uncommon/Rare/Legendary/Mythic return
1/2/3/4/5 Scrap. This is not a Diablo IV salvage table. Enhancement and other
upgrades do not increase returns. Salvage permanently consumes the item.
Equipped items, saved-loadout items and items containing gems are protected.
Scrap is stored once in character 1's inventoryV2.materials for the account/server,
shared by all three characters, with a 1,000,000,000 technical storage cap.
The equipment endpoint derives yields and atomically removes/credits with a
revision check; client build saves cannot edit this balance.
Old saves without material balances read as zero. No refresh generates resources.
Alloy, Core Shards, Data Keys, recipes and spending costs remain pending.


## Starter equipment recipes
Custom IRONCLAD costs: Common 5 Scrap, Uncommon 10 Scrap, Rare 20 Scrap.
One item per craft. All ten equipment slots are supported. Weapons let players
choose ranged or melee types; ranged type/model pairs must match. Generated items
use existing rarity base/affix ranges, Crafted origin, rank 1, no upgrades/gems.
Costs exceed salvage returns, so crafting/salvaging cannot create Scrap.
Shared materials and the new item commit in one revision-checked database update.
Legendary/Mythic/gem recipes, additional materials and upgrade prices remain pending.
