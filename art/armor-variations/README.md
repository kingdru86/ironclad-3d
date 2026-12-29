# Ironclad armor variations

Each row gives the new style suffix. The existing 01 sets are unchanged.

| Suffix | Plate | Leather | Cloth |
| --- | --- | --- | --- |
| 02 | Wyrmguard | Wayfinder | Ember Sage |
| 03 | Dawnwing | Red Fox | Lotus Keeper |
| 04 | Glacier | Night Raven | Frost Oracle |
| 05 | Dreadhorn | Snow Lynx | High Scholar |
| 06 | Praetorian | Dune Runner | Stormcaller |
| 07 | Jadeguard | Corsair | Moon Seer |
| 08 | Star Regent | Wild Hunt | Solar Hierophant |

Models live in `godot/next/modules/appearance/gear/models/`. Use `<family><suffix>_<piece>.glb`, for example `leather03_shoulders.glb`. Each set includes head, shoulders, chest, arms, hands, legs and boots. The chassis slot uses chest and drive uses boots. All pieces use the shared 76-joint rig and linear vertex colors with #FEC639 trim.

The two sheets show the Godot wardrobe assemblies rendered in Blender with common rarity trim. The models were tested against the wardrobe and both LOD1 bodies from the art integration branch. The game still needs style registration and item selection for these sets. Keep existing style IDs unchanged.
