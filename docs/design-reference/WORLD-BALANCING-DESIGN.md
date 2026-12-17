# World Balancing & Admin Configuration — Owner Design (2026-11-29)

**Status:** Approved direction / implementation specification, NOT implemented. Codex should preserve current player saves, existing world identities, and live behavior until a reviewed migration and tests are ready.

## Owner decisions versus tuning proposals

| Parameter | Seasonal | Blitz | Eternal | Decision status |
| --- | --- | --- | --- | --- |
| Round | 8 months | 5 months | No scheduled reset | Existing design |
| Target/ceiling Battle Power | **2,000** | **2,000** | **25,000 initial candidate** | Seasonal and Blitz selected; Eternal provisional |
| XP rewards | 1× | **4.5×** | 1× initially | Blitz selected/existing |
| Credit rewards | 1× | **4.5×** | 1× initially | Blitz selected/existing |
| NPC-controlled credit costs | 1× | **4.5×** | 1× initially | Blitz owner direction; not fully implemented |
| Item power and level ceiling | Standard | Same as Seasonal | Expand independently | Design direction |
| Character level cap | 70 | 70 | 140 **candidate, expandable** | 70 currently implemented globally; Eternal value not locked |
| Rebirth cap | Higher than current 3; 5 discussed | Same as Seasonal | 20 **candidate, expandable** | Provisional; do not silently change |
| Loot/material acquisition | 1× | ~1.5× **candidate** | 1× initially | **Not approved/finalized**; simulator should tune |
| Upgrade success odds | Existing odds | Same | Existing odds | Initial proposal |

**Critical clarification:** 4.5× XP does not imply 4.5× BP. Blitz and Seasonal share the same attainable endgame BP; Blitz levels faster, but 4.5× earnings and prices preserve similar NPC purchasing power. Do not automatically multiply player-set market prices, premium/IXC purchases, real-money goods, or transfer value. Keep inventory/currency/character progression isolated by world.

**BP ceiling must reflect real progression.** Do not merely clamp displayed BP to 2,000 while uncapped combat stats grow. Rework legitimate BP contributions from level/attributes, equipped items, rarity, enhancement/endowment, sockets/gems, affixes, rebirth and set bonuses; avoid exploitable slot/class advantages. BP and actual combat power must remain coherent. Confirm whether ascension/godhood bonuses count inside or outside ceilings in a separate decision. Eternal will eventually use substantially higher level and rebirth limits; never hard-code 140/20/25,000 as a permanent game-wide ceiling.

## Admin: World Balancing

Protected admin section with three selectable world profiles and typed, constrained fields:
- Progression: level cap; rebirth cap; XP multiplier; attribute point gains; BP ceiling/scale.
- Economy: credit reward/cost multipliers; NPC trader, repair, crafting, forge costs; market tax where supported.
- Equipment: loot/material rates, rarity weights, enhancement limits and odds (when implemented).
- Combat: difficulty and matchmaking tuning, validated independently from displayed BP.
- World schedules: round length, next-round effective settings and reset policies.

Back configuration with database rows per world, validated server-side schemas, versioning, authorization using existing granular admin permissions, change auditing (actor, old/new, timestamp, reason), rollback and dry-run preview. Configure effective date: safe reward/cost changes can apply to future transactions; progression cap and item-affecting changes should be staged for a new round or require a compatibility/migration preview. Existing characters, equipment, historical HOF entries and active battles must not silently be rewritten or invalidated. Existing global defaults are the fallback until configuration has been explicitly initialized.

## Implementation outline (Codex)
1. Inventory all current hard-coded rule consumers: `public/game/items-engine.js`, `lib/servers.ts`, shared combat/reward logic, server claim validation, admin APIs/UI, AI advancement and HOF projections. Current code has global `levelCap:70`, `rebirthCap:3`, and a computed item/player BP, not a real world-level cap.
2. Introduce a typed, **server-trusted** world balance resolver keyed by world ID/mode and config revision. Ensure both browser previews and trusted server combat/rewards use the same active revision (no client-authoritative prices/rewards).
3. Add admin read/preview/write endpoints and UI; permission-check each mutation. No executable scripting in configuration.
4. Make all affected operations transactionally consistent: server determines price and reward at the moment of action; avoid rounding exploits and stale client quotes; preserve idempotency of battle claims and purchases.
5. Add a simulation/testing harness for casual, consistent, dedicated and extreme player schedules: median/percentile BP by week, time to level cap, rebirth, currency purchasing power, loot/upgrade bottlenecks, and PvP imbalance. The proposed five-month Blitz target is regular players advancing steadily while exceptionally active players approach 2,000 nearer the end—not universal automatic max BP. Tune with evidence, not invented numbers.
6. Roll out changes per world only after save-migration, HOF, existing-item, PvP, AI and round rollover regression checks. Do **not** claim deployment from a GitHub merge.

## Acceptance criteria
- Admin can adjust/test/revert each world separately without code edits.
- Seasonal and Blitz can genuinely reach approximately 2,000 through valid progression; neither can exceed its agreed ceiling through normal build configurations once balance is implemented.
- Blitz applies 4.5× to appropriate *credit-denominated controlled costs* and XP/credit rewards, without scaling item combat stats or premium prices.
- Eternal can advance beyond Seasonal levels/rebirths using configurable limits without breaking earlier saves or shared systems.
- No arbitrary BP-only display clamp, reward duplication, cross-world wealth transfer, or silently changed historical results.
