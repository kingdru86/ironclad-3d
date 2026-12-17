# Autonomous AI Players & Agency Rivals — Owner Design (2026-11-29)

**Status:** Owner-approved design direction and editable admin concept; NOT implemented by this document. Applies to **10 standard bots (slots 0–9)** and **6 agency rivals (slots 10–15)**, per active world. Preserve existing saved identities, public character IDs, combat history and inventory.

## Outcome: believable independent players

AI characters must earn real progress under the *same* combat, equipment, economy and level/rebirth rules as humans. They should **not** be synchronized in wins, levels, BP or play hours, and must not be scripted to occupy fixed leaderboard ranks. Some struggle establishing early leveling; some excel; some farm resources, accumulate credits and neglect XP; some live in PvP arena; some make bad purchases, challenge overly strong rivals, recover or change strategy over time. Wins/losses and progression must derive from actual actions rather than fake ranking increments.

### Personality and decision controls

Create persistent per-bot profiles, independently editable by world:
- Slider traits, 0–100: aggression, risk tolerance, ambition, patience, decision quality (not bonus INT stats), adaptability, credit discipline, PvP preference, resource farming preference. Additional configurable tendencies: PvE grinding, repair conservatism, loot valuation, gear upgrading, PvP opponent selection, rebirth timing, retreat, and social/market behaviors *only once such systems exist*.
- Preferred activity allocations (PvP/PvE/farming/shopping/forging/rest) as weighted preferences, validated/normalized; not unconditional fixed percentages. Conditions like low supplies, injured state, missing matchmaking, no available currency, or class requirements can override preferences.
- Separate activity budget, schedule, cooldowns, rest/chance-to-be-idle, optional session patterns and capped actions per unit time. Different bots act at different speeds, *without online human prerequisite*. Rate limits apply fairly per world; admin can pause/resume.
- Profile presets: Arena Addict, Resource Farmer, Struggling Survivor, Power Leveler/Fast Learner, Balanced Strategist; randomized reproducible profiles on bot creation; Clone, Save as Preset, Reset and per-bot override.
- **Custom arguments / behavior instructions:** admin can enter plain-language goals (e.g. `Prefer PvP against similarly ranked opponents; when repair kits < 2, farm credits; spend on weapons first`). Parse/compile them into a **bounded, auditable allowlisted rules DSL/JSON** with supported predicates, priorities and actions. Show compiled preview and validation errors; never execute free-form code or let prose bypass combat/economy/permissions. An LLM is *optional for authoring*, not required for each live decision; deterministic engine executes saved rules.

Illustrative rules:
```yaml
name: Arena Addict
goals:
  - activity: pvp
    weight: 85
  - activity: farm
    weight: 15
conditions:
  - when: "repair_kits < 2"
    then: "earn_credits_or_buy_repairs"
  - when: "pvp_win_rate_last_20 < 0.4"
    then: "hunt_for_equipment"
opponent_max_bp_ratio: 1.15
upgrade_priority: [weapon, armor]
review_after_battles: 20
```
This is **illustrative**, not an executable schema or a promise those actions are already implemented. Only accept predicates/actions supported by actual game APIs.

### Six agency rivals

Keep NSA, NSA Headquarters, CIA, CIA Headquarters, FBI, FBI Headquarters as fixed recognizable identities, but make their priorities/personality editable independently. Example themes: NSA aggressive; NSA HQ strategic; CIA opportunistic loot; CIA HQ economic; FBI defensive; FBI HQ competitive. **Themes are defaults, not guaranteed win rates or free BP.** All six follow normal progression and purchases; no free consumables, artificial rank boost, or synthetic victories. Initial legacy calibrated agency BP and NPC-bound items require explicit compatibility/migration design before being altered.

### Admin: AI Character Manager

In the protected Admin Panel, world selector + category tabs (Standard Bots / Agency Rivals), per-character details and edit form:
- Username (standard bots; agency display names fixed by default), archetype/class-compatible build and equipment, progression/XP/rebirth, wins/losses, BP breakdown, credits/inventory, past activity and current state.
- Trait sliders (0–100), activity weights, behavior rules textarea, preset selection, risk and matchup thresholds, goals, activity interval/budget, enabled/paused status, optional randomize/clone.
- Activity feed: most recent genuine saved actions; wins/losses, battles, items gained, XP, credits spent/earned, stalled bots, tick health and schedule lag.
- Admin-authorized **Run one test action**, Pause/Resume, Preview next decision; audit all edits and exceptional state corrections, protect with existing granular admin roles. Test controls must not bypass normal combat/claim idempotency; separate dry-run from live turn.
- Editing personalities must **not grant attributes, BP, items or wins**. Direct character edits, if enabled for corrections, require elevated permission, reason and separate audit.
- Save per-world settings, explicit versioning, strong numeric bounds, input sanitization, compatibility on round reset, and clear active-vs-scheduled configuration.

### Reliable unattended progression

**Primary tick owner must be server-side**, not a browser heartbeat, page reload, automatic refresh or presence of online humans. Page visits may offer a *bounded, lock-protected fallback* to check overdue work, but cannot be the only activation path and must never reward twice.

Current implementation audit (2026-11-29):
- `lib/active-ai.ts`: standard bot advancement is gated by a human `player_presence` heartbeat within 90 seconds and a 45s world lease. Remove the presence dependency when autonomous scheduling is stable; avoid two competing schedulers processing the same bots.
- `lib/agency-ai.ts`: six agency rivals advance via a 60s world lease and save genuine activity + HOF data.
- `.github/workflows/agency-rival-schedule.yml` and `app/api/internal/agency-tick/route.ts`: signed five-minute GitHub Actions fallback with up to five ordinary one-minute ticks. Scheduled cadence has previously been inconsistent. Current checklist also records a hosted page-read fallback; **verify the actual code path and live scheduler health before changing triggers**.
- `lib/active-ai-engine.js`: existing actions are combat, loot, upgrade, and rebirth dependent on existing game state. A single simulated 'decision' is not necessarily a completed battle/win; avoid treating turns as victories.

Recommended scheduler: one authorized, durable periodic worker/cron for all AI categories. Use per-bot due times or explicit bounded work budgets, row/version-based atomic leases, idempotency keys, retry/error logs and bounded catch-up. Avoid runaway CPU/database cost and exploit loops, especially from page refreshes. Keep per-world rank/round isolation and historical snapshots. Distinguish 'recently acted' from 'currently logged in'; do not fake online human presence.

### Decision logic

At each due opportunity: check state and current constraints → score permitted activities from sliders/goals/rules and recent outcomes → choose legal action → execute existing trusted game engine → persist the result atomically → update HOF/activity statistics. Respect injury, equipment compatibility, cash balances, loot, repairs, PvP match availability and world-specific progression caps. Reassess choices after rolling windows of battles, upgrades or economic outcomes. Adaptation should vary behavior but **not self-modify unrestricted rules or bypass admin-set hard bounds**. Include randomness via seeded tests to produce both talented and struggling bots without arbitrary free stat grants.

PvP fairness: human-vs-AI matchmaking and ranked eligibility must be explicit; bot-vs-bot cannot manufacture unlimited ranks/wins or collude. A bot who focuses on PvP may level slower than farmers/PvE hunters, and a resource specialist may be wealthy but low-level.

### Delivery / test sequence for Codex

1. Stabilize truly unattended scheduler for standard and agency AI and confirm activity progresses without human traffic.
2. Introduce per-bot persisted profiles + migration defaults (do not overwrite existing callsigns or agency character IDs), validated evaluator and deterministic seeded unit tests.
3. Build protected admin UI with sliders, presets, rule editor, preview/validation and persistent save.
4. Integrate lawful farming, PvP, trade, equipment decisions progressively as those game APIs exist; do not fabricate missing game systems.
5. Simulate many bots across weeks under Seasonal/Blitz/Eternal configs and compare distributions of level, wins/losses, BP, resources, activity types and action frequency. Prove no artificial stat boosts or duplicate claims.
6. Hosted smoke-test separate world isolation, round rollover, leaderboard, genuine saved activity, page-refresh idempotency, cost and scheduler cadence. Do not claim GitHub merges deploy the ChatGPT Site.

## Completion criteria
- Bots perform and persist real actions for extended periods when no human is active.
- Distinct profiles create meaningfully different strategies, advancement and win/loss distributions without artificial win/BP adjustments.
- Admin can edit sliders and custom rules for each bot and agency rival, see exactly how rules are interpreted, and safely undo changes.
- Scheduled work survives errors/downtime with bounded catch-up and never duplicates battle rewards or creates phantom online players.
- All worlds retain isolated character, progression and HOF state and honor active world balance configuration.
