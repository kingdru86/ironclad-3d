# Stats table (the one place every combat stat is defined)

Adding a stat means adding one row here, not a module. Rows marked "built" already exist in the combat code.
Columns: **Stat** (id) | **What it does** | **Range** | **Level 1 default** | **Comes from** | **Status**

| Stat | What it does | Range | Default | Comes from | Status |
|---|---|---|---|---|---|
| life | Hit points | 50 to 2000 | class | class, level, gear | built |
| armor | Blocks physical damage | 0 to 1000 | class | class, gear, buffs | built |
| resistance | Blocks magic damage | 0 to 1000 | class | class, gear, buffs | built |
| damage | Low and high damage per hit | 1 to 500 | class | class, level, gear | built |
| crit_chance | Chance to hit critically | 0 to 0.75 | class | class, gear, buffs | built |
| crit_damage | Critical hit multiplier | 1.0 to 5.0 | 1.5 | gear, buffs | new |
| dodge | Chance to avoid a hit | 0 to 0.5 | class | class, gear, buffs | built |
| attack_speed | Swings per second | 0.25 to 3.3 | class | class, gear, buffs | built (as interval) |
| range | Attack reach in metres | 1.5 to 40 | class | class | built |
| hits_per_swing | Hits in one swing | 1 to 4 | class | class | built |
| life_regen | Life per second out of combat | 0 to 50 | 0 | gear, buffs | new |
| mana | Magic points | 0 to 5000 | class | class, level, gear | new |
| mana_regen | Mana per second | 0 to 50 | class | class, gear | new |
| element_power | Extra damage per realm (one value for each of the ten realms) | 0 to 3 | 0 | gear, buffs | new |
| element_resist | Damage taken less per realm | 0 to 0.8 | 0 | gear, buffs | new |
| move_speed | Walking speed bonus | 0 to 0.5 | 0 | gear, buffs | new |
| lifesteal | Share of damage returned as life | 0 to 0.3 | 0 | gear, buffs | new |
| *(your stat)* | | | | | |

How one row turns into game behaviour: each stat names what it changes in the hit pipeline (damage, chance, defence or
resource), so the Stats module needs no new code for a new row of an existing kind. A stat that needs new rules, such as
elements or mana costs, gets its small module under the combat parent instead.
