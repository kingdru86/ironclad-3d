extends RefCounted
## Archer skills for skill.gd: arrows and wind. Leaf green, then cyan, violet, gold and
## white-gold as the levels rise.

const GLOW := [Color(0.55, 0.9, 0.45), Color(0.35, 0.85, 1.0), Color(0.66, 0.42, 1.0), Color(1.0, 0.82, 0.35), Color(1.0, 0.95, 0.75)]

const SKILLS := {
	"piercing_shot": {"name": "Piercing Shot", "levels": ["Shot", "Piercing Shot", "Rending Shot", "Sundering Shot", "Starpiercer"],
		"glow": GLOW, "impact_s": 0.25, "shake": [0.02, 0.03, 0.05, 0.08, 0.12], "dim": [0, 0, 0, 0.1, 0.25],
		"parts": [
			{"part": "projectile", "kind": "arrow", "speed": [36, 40, 44, 48, 55], "size": [1.0, 1.2, 1.4, 1.7, 2.2], "arc": 0.15, "impact": [
				{"part": "sparks", "at": "hit", "count": [12, 18, 26, 36, 50]},
				{"part": "ring", "at": "hit", "radius": [1.2, 1.6, 2.0, 2.6, 3.4], "dur": 0.3},
				{"part": "shell", "at": "hit", "height": 1.1, "radius": [0.6, 0.8, 1.0, 1.3, 1.8], "dur": 0.25},
				{"part": "puffs", "at": "hit", "from": 3, "dir": "forward", "spread": 20, "count": [0, 0, 16, 22, 30], "speed": 6.0, "size": 0.35, "height": 1.1},
				{"part": "light", "at": "hit", "from": 4, "energy": [0, 0, 0, 6, 9]},
				{"part": "beam", "at": "hit", "from": 5, "radius": 0.7, "height": 7.0, "dur": 0.5},
			]},
			{"part": "puffs", "at": "front", "ahead": 0.6, "kind": "mist", "count": [6, 8, 10, 12, 16], "speed": 1.5, "size": 0.4, "height": 1.4},
		]},
	"scatter_volley": {"name": "Scatter Volley", "levels": ["Volley", "Scatter", "Hail", "Storm Volley", "Sky Rain"],
		"glow": GLOW, "shake": [0.02, 0.03, 0.04, 0.06, 0.08],
		"parts": [
			{"part": "cone", "angle": [40, 45, 50, 55, 60], "range": 8.0, "dur": 0.35},
			{"part": "projectile", "kind": "arrow", "count": [5, 5, 7, 7, 9], "fan": [40, 45, 50, 55, 60], "speed": 34, "arc": 0.4, "impact": [
				{"part": "sparks", "at": "hit", "count": [6, 8, 10, 12, 16], "power": 0.6},
				{"part": "ring", "at": "hit", "from": 2, "radius": 1.0, "dur": 0.25},
			]},
			{"part": "projectile", "delay": 0.18, "from": 4, "kind": "arrow", "count": [0, 0, 0, 5, 7], "fan": [0, 0, 0, 40, 50], "speed": 34, "arc": 0.5, "impact": [
				{"part": "sparks", "at": "hit", "count": 8, "power": 0.6},
			]},
			{"part": "projectile", "delay": 0.36, "from": 5, "kind": "arrow", "count": 9, "fan": 55, "speed": 34, "arc": 0.6, "impact": [
				{"part": "sparks", "at": "hit", "count": 8, "power": 0.6},
				{"part": "puffs", "at": "hit", "kind": "mist", "count": 6, "speed": 1.5, "size": 0.5},
			]},
		]},
	"windstep": {"name": "Windstep", "levels": ["Sidestep", "Windstep", "Gale Step", "Tempest Step", "Zephyr Dance"],
		"glow": GLOW,
		"parts": [
			{"part": "dash", "back": [6.0, 6.0, 6.5, 7.0, 8.0], "arc": 1.0, "dur": 0.35, "lines": [3, 4, 5, 6, 8]},
			{"part": "puffs", "kind": "mist", "count": [10, 14, 18, 24, 30], "speed": 3.0, "size": 0.6, "height": 0.6},
			{"part": "ring", "radius": [1.5, 2.0, 2.5, 3.0, 3.5], "dur": 0.3},
			{"part": "shell", "from": 2, "mode": "hold", "height": 1.0, "radius": 0.7, "dur": 0.25, "gain": 0.8},
			{"part": "puffs", "at": "front", "ahead": [-6.0, -6.0, -6.5, -7.0, -8.0], "delay": 0.35, "kind": "mist", "count": [8, 12, 16, 20, 26], "speed": 2.0, "size": 0.5},
			{"part": "orbit", "at": "front", "ahead": [-6.0, -6.0, -6.5, -7.0, -8.0], "delay": 0.35, "from": 3, "count": [0, 0, 5, 7, 9], "radius": 0.9, "dur": 1.5},
			{"part": "puffs", "at": "front", "ahead": [-6.0, -6.0, -6.5, -7.0, -8.0], "delay": 0.35, "from": 4, "shape": "ring", "radius": 0.8, "dir": "up", "emit": 1.5, "count": [0, 0, 0, 30, 45], "size": 0.3, "speed": 1.2},
			{"part": "glyph", "at": "front", "ahead": [-6.0, -6.0, -6.5, -7.0, -8.0], "delay": 0.35, "from": 5, "kind": "sigil", "dur": 1.5},
		]},
	"hawks_eye": {"name": "Hawk's Eye", "levels": ["Focus", "Hawk's Eye", "Eagle Eye", "Falcon Sight", "Sky Sovereign"],
		"glow": GLOW, "dim": [0, 0, 0, 0.1, 0.2],
		"parts": [
			{"part": "glyph", "follow": true, "kind": "eye", "height": 2.4, "dur": 2.5, "size": [0.6, 0.7, 0.8, 0.95, 1.1]},
			{"part": "zone", "follow": true, "radius": [1.0, 1.2, 1.5, 1.8, 2.2], "dur": 2.5, "fill": 0.1},
			{"part": "ring", "radius": [2.0, 2.5, 3.0, 3.5, 4.5], "dur": 0.4},
			{"part": "orbit", "follow": true, "from": 2, "count": [0, 3, 5, 6, 8], "radius": 0.8, "height": 1.6, "dur": 2.5},
			{"part": "cone", "from": 3, "height": 1.4, "angle": 14, "range": [0, 0, 8.0, 11.0, 14.0], "dur": 1.0},
			{"part": "puffs", "follow": true, "from": 4, "shape": "ring", "radius": 0.6, "dir": "up", "emit": 2.5, "count": [0, 0, 0, 25, 40], "size": 0.25, "speed": 1.0},
			{"part": "beam", "from": 5, "radius": 0.9, "height": 6.0, "dur": 0.7},
		]},
	"rapid_barrage": {"name": "Rapid Barrage", "levels": ["Barrage", "Rapid Fire", "Arrow Storm", "Hail of Arrows", "Thousand Arrows"],
		"glow": GLOW, "shake": [0.02, 0.02, 0.03, 0.04, 0.06],
		"parts": [
			{"part": "zone", "radius": 1.2, "dur": 2.0, "fill": 0.1},
			{"part": "projectile", "kind": "arrow", "count": [6, 7, 8, 10, 12], "stagger": [0.33, 0.28, 0.24, 0.19, 0.15], "fan": 4, "speed": 45, "arc": 0.1, "impact": [
				{"part": "sparks", "at": "hit", "count": [8, 10, 12, 14, 16], "power": 0.6},
				{"part": "ring", "at": "hit", "from": 3, "radius": 1.0, "dur": 0.2},
			]},
			{"part": "puffs", "follow": true, "from": 2, "shape": "ring", "radius": 0.5, "dir": "up", "emit": 1.8, "count": [0, 20, 28, 36, 45], "size": 0.25, "speed": 1.0},
			{"part": "projectile", "delay": 1.9, "from": 5, "kind": "arrow", "size": 3.0, "speed": 50, "arc": 0.1, "impact": [
				{"part": "shell", "at": "hit", "height": 1.1, "radius": 2.0, "dur": 0.3},
				{"part": "sparks", "at": "hit", "count": 60, "power": 1.2},
				{"part": "ring", "at": "hit", "radius": 3.5, "dur": 0.4},
				{"part": "light", "at": "hit", "energy": 8},
			]},
		]},
}
