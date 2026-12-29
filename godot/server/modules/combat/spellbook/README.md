# Combat: Spellbook (`combat-spellbook` 0.1.0)

Spells must be learned before they can be cast, and each spell belongs to certain classes.

| Spell | Classes | Level | Gold (from Elder Wenna) |
| --- | --- | --- | --- |
| Thunder | Sorcerer | 1 | free |
| Shock Burst | Sorcerer | 3 | 50 |
| Heal | Cleric | 1 | free |
| Repair Pulse | Cleric, Paladin | 3 | 50 |
| Phase Drive | Archer, Trojan | 3 | 50 |

Warriors have no spells yet. All of this is the setting `spells`
(`{id: {"name", "classes", "level", "gold"}}`).

## Learning
- **From a teacher:** Elder Wenna (village, service `teach`, op `learn`) teaches your class's
  spells once you reach their level, for their gold.
- **From a spell book:** items `book_<spell>` ("Spell Book: Thunder" ...; use `spell_book`).
  Reading one checks class and level, costs no gold and uses up the book. Books drop from monsters
  for the player who did most damage (`book_chance`: 1.5% regular, 8% elite, 12% enhanced, 50%
  bosses), always one that player's class can use and does not know yet, straight into the bag.

What each character knows is kept with their bag (items part data `spellbook`).

## Casting
The skills part asks `skill_refusal` before every cast: a listed spell is refused with `class`
for another class and `unlearned` until learned. Players are told what they know with combat's
"ready" and every snapshot (`spells`), and with `{"op": "spells", "known", "learned"}` on each
change. The client hotbar and the CLASS SKILLS tab show only learned spells.

## Switched off
Every skill is castable again (only the skills part's own class rule for Thunder and Heal).

Tests: `tests/spellbook_test.gd`, the Elder's part of `tests/village_test.gd`.
