# Ember108 combat animations
One skeleton-only GLB per action. Sampled in place at 30 fps with a stationary Root. Vertical jump travel is on the hips. Use the game controller for horizontal travel. Loop channel_loop and charge_run at import. The other clips are single actions. Bow, shield and weapon attachments are supplied by the game.

The source is the saved Ember108 male test body. The exported skeleton keeps its joint order, bind transforms and parent hierarchy. Standard body and finger joints use mixamorig: names. Additional Ember bones keep their native names. See bone_map.csv for the conversion. Godot may replace colons with underscores. Retarget before use on the 76-joint player currently on main. Preview poses use the Ember test mesh without equipment.

| Action | Last frame (first is 0) | Duration |
|---|---:|---:|
| backflip_dodge | 42 | 1.400 s |
| bow_shoot | 44 | 1.467 s |
| cast_forward | 33 | 1.100 s |
| cast_self | 48 | 1.600 s |
| channel_loop | 60 | 2.000 s |
| charge_run | 20 | 0.667 s |
| cross_slash | 38 | 1.267 s |
| hit_react | 26 | 0.867 s |
| leap | 42 | 1.400 s |
| overhead_chop | 43 | 1.433 s |
| shield_bash | 30 | 1.000 s |
| spin_attack | 39 | 1.300 s |

![Preview](preview.jpg)
