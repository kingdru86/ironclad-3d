# Profile Avatars 1.0.0

Independent free portrait pack with five choices:

- Masked Wanderer: universal gender-neutral default, no visible gendered face.
- Hooded Wanderer: the approved masculine hooded-survivor direction.
- Ranger, Mage and Guardian: three original female presentations.

All players can choose any portrait; selection does not change class or appearance
in gameplay. No gender restriction or purchase is required. Portraits are original
generated artwork, not copied characters or photographs of real people.

The client contributes `profile.avatar` and `profile.avatar-picker` UI factories.
The shared dashboard embeds them; the core does not import this pack directly.
Choose a portrait in Profile. The authenticated server saves the requesting
account's selected catalog ID and ignores any supplied target username. Arbitrary
paths/IDs are rejected. Portraits remain public identity metadata to authenticated
community users, independently of private bio/status content.

The server companion is `godot/server/modules/profile-avatars`. State belongs to
namespace `profile-avatars`, document `avatars`. MySQL uses the generic core module
document store and migration 002; JSON development mode uses the persistent server
data directory. No choice is authoritative merely because it is cached locally.
Disabling the module preserves data and removes its UI registrations; the dashboard
falls back safely. A full application restart fetches the saved account selection.

The HTTP integration suite verifies universal defaults, selectable female portraits,
server ownership, invalid-path rejection, restart and disable/re-enable persistence.
Real Windows/Android cross-device execution remains a separate verification gate.

For future additional art, original portraits keep the style consistent. Licensed
packs may be sourced from itch.io, OpenGameArt or ArtStation, but each individual
asset's commercial-use, redistribution and attribution terms must be checked first.
Do not assume an entire marketplace uses one license.
