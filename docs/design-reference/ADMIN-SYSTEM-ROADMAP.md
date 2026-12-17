# Administration System — Navigation-First Foundation (2026-12-01)

## Owner directive — 2026-12-14: Staff management first

Defer AI development until last. Staff management must support a persistent, extensible rank registry with four default ranks: Owner, Administrator (Admin), Moderator, and Support. The Owner can create additional custom ranks, rename custom ranks, configure granular permissions, assign/revoke ranks on existing accounts, and remove unused custom ranks. Default ranks remain available; the Owner rank and trusted owner identity must be protected against deletion, demotion, unauthorized assignment, or permission reduction. Enforce permissions on the server, deny by default, and audit rank creation, edits, assignment, revocation and deletion. Reject deletion of assigned ranks until assignments are resolved. Do not expose credentials or permit privilege escalation. Exact non-owner default permission grants remain subject to policy verification before enabling them. Preserve existing admin styling and navigation. Add separate Staff Ranks, Create Rank, and Manage Staff destinations. This is a design directive, not an implementation or test claim.

## Functional module foundation — 2026-12-01

The previously setup-only `/admin/tools/[slug]` destinations now use `lib/admin-tool-data.ts` to display **real, server-authorized, read-only records**, not filler notes:
- Player inventory: search by user ID, cell number, callsign or username; list saved characters, equipment items, stack quantities, backpack and vault summaries, each world and revision.
- Player stats: find saved characters, current level, rebirth, XP, attributes and calculated BP.
- AI behavior: browse saved per-world standard and agency pilots and link to their existing character profiles. No persistence for personality sliders yet.
- Items: view current equipment slots, rarity tiers, recipes and consumables; link to existing item grants.
- Enemies & shops: view actual combat reward tiers and item/recipe definitions, *not* fabricated world bosses or player markets.
- Staff: view currently configured owner-role counts without revealing identities or implying that role grants can be edited.
- Bank logs: filter recorded vault/bank-like ledger entries by search and world.
- System events / Round control: show actual world/status information; the background scheduler does not yet produce a complete persistent error/event history.
- Settings: live world registry table with round number, status, reward multiplier, round-end date and links to real administrative tools.
- All 13 linked tools resolve to an allowed slug; unknown slugs 404. The existing active edit/publish/grant operations remain in their established modules.

**Still not implemented:** Arbitrary staff-role changes, user creation, player/AI edits to items or stats, dynamic shop edits, scheduling changes, manual server rollover, AI personality sliders, account deletion. These require guarded server APIs and audited writes, not misleading fake Save buttons.

**Testing:** Source-level route validation completed. A full build, hosted authenticated owner smoke test, Codex Probe gameplay walkthrough and deploy are pending. GitHub merging alone is not deployment.

## Owner direction
Use MCCodes as the *workflow/navigation pattern*, not its light/teal styling. The admin surface should be Ironclad dark graphite with orange and restrained lime accents. **Prioritize working main destinations and operations now; revisit removing, renaming, combining or visually polishing links later.**

## Live modules already present in the source
- `/admin` administration index, status and navigation
- `/admin/users?type=players` player directory, search and pagination (25 accounts/page), player read-only details and account notes
- `/admin/users?type=ai` read-only AI bot/agency roster with world filter, per-world progression and character link
- `/admin/users?create=1` player-versus-AI selection; **not yet an account-creation backend**
- `/admin/items` existing controlled test item operations
- `/admin/announcements` announcement editing
- `/admin/activity` player activity and admin audit log; `category=income` and `category=item` are supported filters
- `/admin/hall-of-fame` rankings projection reconciliation
- `/admin/wastelands` Wastelands management
- `/admin/settings` settings landing section (read-only planning; no write functionality)

All old non-clickable sidebar entries now navigate to a relevant live screen or a protected `/admin/tools/[slug]` setup page. **A navigable setup page is not a working mutation tool.** It must never imply stats, inventory, guilds, shops, user creation, staff permissions or AI behavior are actually editable when they are not.

## Next functional implementation phases
1. **Player editor:** select account/world/character. Read full saved character, XP, attributes, inventory, equipped gear, stash/bank and genuine progression. Add audited, server-validated editing with revision checks and HOF synchronization.
2. **AI editor:** support existing standard/agency pilots with equivalent read and write tools. Preserve pilot-slot identities, real battle outcomes and concurrent scheduler safety. Admin-custom names must survive `migratePilotName`. Implement personality sliders and bounded behavior rules; do not claim the current scripted PvE engine already supports them.
3. **Create User:** select Player or AI. Player creation must use real verified account enrollment/invitations, never fake auth IDs. AI creation must handle current fixed 16-slots-per-world limit safely; expand identity, HOF and tick capacity before adding arbitrary bots.
4. **Moderation:** soft-disable/archive with explicit confirmation, clear authority and audited history. Avoid destructive delete of live game records.
5. **Inventory/item and worlds:** validated game-rule edits, world-specific balancing and round controls with safe previews and permissions.
6. **Staff roles and logs:** implement granular role grants plus filters/ledger entries for bank, system events and item operations where currently missing.

## Release checks
- Every sidebar link opens its intended route for authorized administrators; all unknown `/admin/tools/<slug>` paths return 404.
- All supported query filters are valid; no fake live actions on setup pages.
- Mobile 25-row player/AI directories remain usable, and login permissions are enforced server-side.
- Play as **Codex Probe** through relevant ordinary player flows before claiming gameplay changes deployed. Navigation changes require an authenticated owner/admin browser smoke test. Do not claim GitHub merges deploy the ChatGPT Site.
