# Appearance 0.1.0 (client)

Draws every player as the look the server gives. A look belongs to the character, never to its class.

| Module | Does | Switched off |
|---|---|---|
| `appearance` (parent) | the bodies, MENU > LOOK, the character preview and the BODY & SKIN and HAIR creation pages | everyone is the usual figure; creation has only its own pages |
| `appearance-skin` | 10 skin tones, lightest to deepest (porcelain, fair, warm, olive, tan, bronze, chestnut, brown, deep, ebony) | the painted skin |
| `appearance-hair` | hair colours | the painted hair |
| `appearance-gear` | worn armour, and what each hand holds | the bare body, empty hands |
| `appearance-cape` | the worn cape and its swing | no cape |

Each part needs only the parent and never another part. The parent's calls for parts are listed at the
top of `provider.gd`; it draws through actor-motion's events and never touches its code.

## Adding art

Drop a file in and it is used; no code changes.

- `gear/models/<style>_<piece>.glb`: styles `plate01`, `leather01`, `cloth01` (an item's model number 0, 1
  or 2), then townsfolk clothes for looks the server gives (villagers): `apron01` 3, `dress01` 4,
  `robe01` 5, `vest01` 6, `hat01` 7, `cap01` 8; pieces `head`, `shoulders`, `chest`, `arms`, `hands`,
  `legs`, `boots`. Guards wear `cape03`, bandits hooded `leather01`, the Bandit Chief `cape02`. A piece that cannot fit
  both bodies is two files ending in `_male` and `_female`. A missing style borrows `plate01`.
  Plate, leather and cloth also have seven later styles each, `plate02`..`plate08`,
  `leather02`..`leather08`, `cloth02`..`cloth08`: a worn piece sent as [model, rarity, style] with
  style 1-7 wears `<family>NN` (style + 1); a missing file falls back to that family's `01`.
- `cape/models/cape01.glb` to `cape03.glb` (all three exist).
- Bodies and gear: one skinned mesh with one surface, at most four bones to a corner, the shared 76 bone
  names, flat colours in the vertex colours. Capes add `Cape_L_1` to `Cape_R_3`.
- The skin colour `#B9784C`, hair `#1E2B58` and trim `#FEC639` are swapped by the game: skin and hair for
  the player's choice, trim for the item's rarity.
- Never name a file after a class.

## How it is drawn

`wardrobe.gd` leaves out the body regions the gear covers, adds the gear and recolours it, as one mesh: one
draw call per character plus one for a cape. Equal looks share a mesh, up to 48 are kept, and at most one
player is dressed per frame. Beyond 18 m the lighter body is used.

## Tests

From `godot/next`: `--script tests/appearance_client_test.gd` (needs `tools/build_localworld.py` first).

0.1.2: the bare upper arm is shared between the shoulders and arms regions (top 40% under the
pad is "shoulders", the rest "arms", `wardrobe.SHOULDER_CAP`), so shoulders worn alone no longer
cut the upper arm away.

`appearance.dress {key, look, like}` dresses another module's stand-in (the profile showcase)
in a look; an empty look borrows the look already shown for `like` ("local" is your character).

## Character creation

Creation is a run of pages (see `scripts/screens/character_screens.gd`). Appearance adds
`character.preview`, the turning figure shown beside every page, and one page for each entry of
`CREATION_PAGES` (`character.page.20_body` BODY & SKIN, `character.page.30_hair` HAIR). A part's
`option()` names its page with `"page"` (body when it has none); a page no switched-on part offers
anything for is left out. MENU > LOOK in game still shows every choice on one panel.

### Ember lighting · 0.1.9

Both detail levels and the picker use the wardrobe's shared cel material. UV2.x marks the original hair triangles before recoloring. Apparel uses soft highlights and capes share the shader. The wardrobe already supplies sRGB colors. Point lights attenuate separately from the directional shadow tint. Based on FancifulCrow's CC0 Stylized Character Shader (https://fancifulcrow.itch.io/animecharactershader). This variant uses the live vertex-painted models. The separate Phase 12 study uses textured materials.
