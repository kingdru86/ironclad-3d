# Free Zodiac theme pack 1.0.0

15 independent `.tres` resources use the shared core UI token contract:
System, Dark, Light and all 12 Zodiac themes. Catalog order does not change the
shared Community Hub layout. Every resource is free; there is no purchase gate.

| Zodiac | Official gemstone | Accent |
|---|---|---|
| Aquarius | Garnet | #9B2335 |
| Pisces | Amethyst | #A76CE5 |
| Aries | Aquamarine | #42DCCA |
| Taurus | Diamond | #DCECFF |
| Gemini | Emerald | #00C878 |
| Cancer | Pearl | #F0E5D5 |
| Leo | Ruby | #E83145 |
| Virgo | Peridot | #A5C639 |
| Libra | Opal | #C5DDE8 |
| Scorpio | Sapphire | #2855D9 |
| Sagittarius | Topaz | #E6A332 |
| Capricorn | Turquoise | #30B5B0 |

Resources define primary/secondary accents, backgrounds, panels/cards, buttons,
selected navigation, subtle borders, normal/muted text, header art and symbol/
gemstone/figure metadata. Highlights and button label colors are contrast-adjusted
without changing the official primary accent. Cancer uses ivory/rose-pearl secondary
tones; Libra has subtle pale Opal lavender/blue accents.

`appearance_service.gd` remains a compatibility facade for existing callers.
It loads resources at runtime, provides the three base themes if this pack is
physically absent, and stores both theme and independent header choice in the
existing `user://ironclad_appearance.cfg`. Older theme preferences still load.
Choose `Follow interface theme` or any individual Zodiac header in Settings.
Changing the interface theme never overwrites an explicit header selection.

The original 12 `.webp` images in `assets/headers` are preserved unchanged. New
source artwork under `artwork` corrects obsolete gemstone labels/colors. Panoramic
3:1 derivatives under `artwork/banners` were outpainted to extend scenery, not
stretched; figures and full medieval nameplates sit at the left. The approved
black ram, bull, twin warriors, crab, lion, maiden, judge/scales, scorpion, centaur,
sea goat, water bearer and twin fish are retained. Original images are never
removed by build cleanup. Corrected portraits are retained as source artwork too.

A content pack can override a theme resource's `header_art` with an imported
Texture2D resource, including an AnimatedTexture `.tres`; custom art paths take
precedence over bundled banners. Actual animated default art is not supplied or
claimed tested. Untrusted executable content packs are not sandboxed.

Tests assert all official values, all 12 panoramic resources, WCAG 4.5:1 normal
text/button/highlight contrast, free availability, invalid selection rejection,
saved preferences and independent headers. The live UI uses the same layout for
all themes; its only responsive variation is size/scroll behavior.
