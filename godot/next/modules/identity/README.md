# Player identity client (`identity` 0.2.0)

- **Left panel card** (`social.identity` slot, used by the community dashboard): the player's cover
  as a banner, a framed portrait, name and User ID (open the profile), the worn title, framed
  badges, presence and what they are playing, guild with a code-drawn crest and rank, the last
  character (level, class, rebirths, version) and **SHOWCASE**.
- **Profile section** (`profile.identity`): on your own profile the title picker and who may see
  each part (character, guild, playing now, equipment); on others' only what they allow.
- **Character Showcase window**: a turning 3D preview of the character in its own small world,
  with the equipped list in rarity colours. It renders only while open and is freed on close.
  The model comes through the `actor_visuals` group (actor-motion), the held weapon from the
  items module's `items.held_model` slot.

Reads `/v1/identity/view`; saves with `/v1/identity/privacy` and `/v1/identity/title`.
Switched off, the dashboard shows its plain account card. Test: `tests/identity_client_test.gd`.

0.2.0: the card shows the presence module's status picker (when it runs) in place of
"● Online", and the **FEATURED** panel on Home (`hub.rail.featured`) lists friends' new badges;
a name opens that profile.
