# IRONCLAD equipment — recovered user specification

This is the implemented reference for the user's equipment system, not a claim that all prior conversations were recoverable.

## Confirmed rules

- Rarity: Common white / 1 BP; Uncommon light green / 2 BP; Rare blue / 3 BP; Legendary red / 4 BP; Mythic purple / 5 BP. Holographic treatment is rarity-colored.
- Enhancement +N adds N BP, through +12.
- Enhancement also increases base armor or weapon damage by 1% of its original value per +1. The bonus is calculated from saved base values, so upgrades do not rewrite existing items. Endowment remains the affix upgrade path; Transmutation remains a separate multiplier.
- Each socket adds 3 BP. Maximum two sockets.
- Each Greater Affix adds 2 BP. A GA upgrades an existing affix and does not add a row.
- Maximum five natural affixes. A rare sixth is only possible through Tempering.
- Player level adds one BP per level.
- Each equipped set item adds 2 BP; a complete set of at least five pieces adds a further 10 BP.
- Rank 10 gems add 15 BP each. Core: red pear/pearl-cut offense. Matrix: blue trillion-cut defense. Circuit: green rose-cut utility. Ten ranks retain each category's geometry; brightness increases with rank.
- Maximum two equipped Crafted Mythics. Found Mythics are limited only by slots.
- Endowment increases all affix values by 4% per level.
- Successful Transmutation stages increase all item stats by 10% per stage, cumulatively, with at most five stages. There is one guaranteed initial opportunity; later opportunities are RNG-gated at decreasing odds and failed continuation can permanently lock modification.
- Voidreign +9 with 3 GAs, two sockets, two rank-10 gems and its set-piece bonus is **58 equipment BP**: 5 + 9 + 6 + 6 + 30 + 2.

## Card order

1. Battle Power: large gold number and emblem, upper left.
2. Rarity, Mythic origin, and rank, upper right.
3. Rarity-colored equipment name with enhancement level.
4. Only the item's actual Greater Affix stars, directly under the name.
5. Large component artwork.
6. Equipment type, icon, and short description.
7. Applicable base armor or weapon damage.
8. Affixes with icons, values, ranges, and GA markers.
9. Up to two sockets and their gems.
10. Unique ability only for applicable Legendary and Mythic items.
11. Centered, full-width Equipment Endowment panel.
12. Footer with Unmodifiable when locked, Durability, and Sell Value; optional light-green set panel below it.

Use content-fit height. Do not recreate the card as a fixed screenshot. The Voidreign armor is extracted from the supplied card; its actual metal perimeter is used as the frame. Other component silhouettes use the game's code-native modular artwork.

## Explicit limits and unrecovered details

- Personal Context retrieval was unavailable and Library searches did not locate the complete written rules.
- Exact GA tier colors/multipliers/thresholds, complete original per-slot stat caps, original drop weights, Tempering odds and Transmutation continuation/lock odds could not be recovered. Existing reference GAs remain supported.
- Enchanting, Tempering, and Transmutation now have server-owned actions, saved attempt history, and workshop controls. The controls stay disabled until their range and chance tables are defined. Tempering can add only one sixth affix after five natural affixes. Transmutation persists its limited opportunities, success count, and permanent lock on a failed final opportunity. Repair remains available when locked.
- Future rolls record one of the three modifier types: flat, percent, or multiplier. Their exact per-stat balance and multiplier combat mapping still require the original values; no multiplier rolls are currently enabled.
- Enabled normal roll ranges are taken from the supplied card: Life 900–1800; Damage Reduction 7–14%; Critical Strike Damage 20–50%; Fire Resistance 40–80; Lightning Resistance 20–80. Displayed values include Endowment; parenthesized ranges are base roll ranges.
- The supplied reference's existing GA flags/rolls are retained. They are not a fabricated definition of original GA thresholds.
- New random item generation is held until slot-specific ranges and drop weights are chosen. Legacy robot components migrate with their existing fixed affixes and do not receive fabricated rolls or sell values. Items already saved by the previous release retain their recorded values.
- Rank 10 gem BP remains the confirmed +15. Intermediate rank BP and the ten-rank stat tables remain unset; the UI shows that those values are pending. Legacy Super Gems retain their original +1 BP without gaining an invented stat effect.
- The current workshop exposes Endowment through +12 as a prototype limit; only enhancement's +12 maximum is confirmed by recovered rules.
- Existing PvP BP damage scaling is still prototype arena tuning (1% per BP gap, bounded at 0.5× / 1.5×).

## Persistence and authority

Inventories are migrated once into the existing user-owned D1 save payload. Old robot fields remain for compatibility. Workshop changes run in `/api/items`, check identity and revision, and save transactionally. New item generation is disabled until its numeric balance configuration is defined. Generic build saves retain the server's equipment records so browser edits cannot overwrite rolls. No schema-owned table is created at request time.
