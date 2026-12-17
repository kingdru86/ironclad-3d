# Sharktooth Island world scale

This document is the source of truth for the third-person 3D rebuild.

- World: 3,500m × 3,500m
- Player reference: 1.8m tall, 0.35–0.4m capsule radius
- Interior ceilings: 3.5–4.0m
- Standard doors: 1.6m × 2.5m
- Standard hallways: at least 2.8m
- Settlements and landmarks: 18–22 total
- Total buildings: approximately 160–200
- Safe starting city: 400m × 400m, approximately 45–55 buildings
- Keep 350–500m between settlements
- Keep hostile towns and raider strongholds 800–1,000m from the safe city
- 40–50% of town buildings should be fully enterable

## Class architecture

The safe city reserves six shared guildhalls for the twelve configurable
classes. Each hall owns trainers, vendors, class quests, and a distinct social
space. Twelve smaller class outposts are placed in the wilderness for master
trainers, high-tier progression, and unique blueprints. The memberships and
names live in `scripts/world_config.gd` so they can change without rewriting
the generator.

`scripts/world_config.gd` contains the constants and generator-facing data.
All future terrain, settlement, building, interior, and streaming systems should
read from that configuration rather than using local measurements.
