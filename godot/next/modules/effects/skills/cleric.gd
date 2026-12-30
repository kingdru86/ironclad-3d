extends RefCounted
## Cleric skills for skill.gd: water and light. Aqua, then blue, teal, silver-lilac and pearl
## white-gold as the levels rise.

const GLOW := [Color(0.45, 0.85, 1.0), Color(0.3, 0.6, 1.0), Color(0.3, 0.95, 0.85), Color(0.75, 0.7, 1.0), Color(1.0, 0.95, 0.8)]

const SKILLS := {
	"heal": {"name": "Heal", "levels": ["Heal", "Greater Heal", "Renewal", "Grace", "Divine Grace"],
		"glow": GLOW, "dim": [0, 0, 0, 0.05, 0.15],
		"parts": [
			{"part": "orbit", "at": "target", "count": [4, 5, 6, 8, 10], "radius": 0.8, "dur": 1.3},
			{"part": "puffs", "at": "target", "kind": "water", "dir": "up", "shape": "ring", "radius": 0.6, "emit": 0.9, "count": [16, 24, 32, 42, 56], "size": 0.25, "speed": 2.0, "rise": 1.0, "height": 0.2},
			{"part": "beam", "at": "target", "radius": [0.5, 0.6, 0.7, 0.85, 1.0], "height": 5.0, "dur": 1.0, "gain": 0.8},
			{"part": "glyph", "at": "target", "kind": "plus", "dur": 1.3, "tint": Color(0.6, 1.0, 0.7)},
			{"part": "ring", "at": "target", "radius": [1.5, 1.8, 2.2, 2.6, 3.2], "dur": 0.45},
			{"part": "shell", "at": "target", "from": 3, "mode": "hold", "height": 1.0, "radius": 1.0, "dur": 1.0, "gain": 0.7},
			{"part": "zone", "at": "target", "from": 5, "radius": 2.5, "dur": 1.3, "fill": 0.25},
			{"part": "light", "at": "target", "from": 4, "energy": [0, 0, 0, 4, 6]},
		]},
	"tidal_wave": {"name": "Tidal Wave", "levels": ["Splash", "Tidal Wave", "Torrent", "Tsunami", "Leviathan"],
		"glow": GLOW, "shake": [0.03, 0.05, 0.07, 0.1, 0.14],
		"parts": [
			{"part": "projectile", "kind": "wave", "count": [1, 1, 2, 2, 3], "stagger": 0.15, "fan": [0, 0, 0, 0, 25], "speed": [14, 15, 16, 17, 18], "size": [0.8, 1.0, 1.15, 1.35, 1.6], "arc": 0.0, "impact": [
				{"part": "puffs", "at": "hit", "kind": "water", "count": [16, 22, 28, 36, 46], "speed": 4.0, "size": 0.45, "rise": -4.0, "height": 0.6},
				{"part": "ring", "at": "hit", "radius": [1.8, 2.2, 2.6, 3.0, 3.6], "dur": 0.4},
				{"part": "shell", "at": "hit", "from": 4, "radius": 1.6, "dur": 0.3, "squash": 0.6},
			]},
			{"part": "puffs", "at": "front", "ahead": 0.8, "kind": "water", "count": [8, 10, 12, 16, 20], "speed": 2.0, "size": 0.35, "rise": -4.0, "height": 0.3},
		]},
	"soothing_mist": {"name": "Soothing Mist", "levels": ["Mist", "Soothing Mist", "Healing Fog", "Sacred Mist", "Spirit Veil"],
		"glow": GLOW,
		"parts": [
			{"part": "puffs", "at": "target", "kind": "mist", "shape": "sphere", "radius": 0.9, "emit": 2.5, "count": [30, 40, 55, 70, 90], "size": 0.7, "speed": 0.4, "rise": 0.3, "height": 1.0},
			{"part": "orbit", "at": "target", "count": [3, 4, 6, 8, 10], "radius": 0.9, "dur": 2.5},
			{"part": "glyph", "at": "target", "kind": "plus", "dur": 2.5, "size": 0.6, "tint": Color(0.6, 1.0, 0.7)},
			{"part": "zone", "at": "target", "from": 3, "radius": [0, 0, 1.6, 1.9, 2.3], "dur": 2.5, "fill": 0.15},
			{"part": "shell", "at": "target", "from": 4, "mode": "hold", "height": 1.0, "radius": 1.1, "dur": 2.5, "gain": 0.5},
			{"part": "beam", "at": "target", "from": 5, "radius": 0.8, "height": 5.0, "dur": 1.0, "gain": 0.7},
		]},
	"purify": {"name": "Purify", "levels": ["Cleanse", "Purify", "Sanctify", "Absolve", "Rebirth"],
		"glow": GLOW, "dim": [0, 0, 0, 0.05, 0.15],
		"parts": [
			{"part": "ring", "at": "target", "radius": [2.0, 2.4, 2.8, 3.3, 4.0], "dur": 0.4},
			{"part": "puffs", "at": "target", "kind": "water", "dir": "up", "count": [14, 20, 28, 36, 48], "size": 0.2, "speed": 3.0, "rise": 1.0, "height": 0.3},
			{"part": "shell", "at": "target", "height": 1.0, "radius": [1.0, 1.2, 1.4, 1.7, 2.0], "dur": 0.35},
			{"part": "beam", "at": "target", "radius": 0.45, "height": 5.0, "dur": 0.6},
			{"part": "glyph", "at": "target", "from": 2, "kind": "sigil", "dur": 1.2, "size": 0.7},
			{"part": "orbit", "at": "target", "from": 3, "count": [0, 0, 5, 7, 9], "radius": 0.9, "dur": 1.2},
			{"part": "zone", "at": "target", "from": 5, "radius": 2.5, "dur": 1.2, "fill": 0.2},
			{"part": "shell", "at": "target", "delay": 0.2, "from": 5, "height": 1.0, "radius": 3.0, "dur": 0.45},
		]},
	"spring_of_life": {"name": "Spring of Life", "levels": ["Spring", "Spring of Life", "Font of Life", "Wellspring", "Eternal Spring"],
		"glow": GLOW, "dim": [0, 0, 0, 0.05, 0.15],
		"parts": [
			{"part": "zone", "at": "target", "radius": [6.0, 6.0, 6.5, 7.0, 8.0], "dur": 3.0, "fill": 0.45},
			{"part": "puffs", "at": "target", "kind": "water", "dir": "up", "emit": 3.0, "count": [40, 60, 80, 100, 130], "size": 0.3, "speed": 5.0, "rise": -8.0, "height": 0.2},
			{"part": "ring", "at": "target", "radius": [6.0, 6.0, 6.5, 7.0, 8.0], "dur": 0.8},
			{"part": "ring", "at": "target", "delay": 1.0, "from": 2, "radius": [0, 6.0, 6.5, 7.0, 8.0], "dur": 0.8},
			{"part": "ring", "at": "target", "delay": 2.0, "from": 3, "radius": [0, 0, 6.5, 7.0, 8.0], "dur": 0.8},
			{"part": "orbit", "at": "target", "from": 3, "count": [0, 0, 6, 8, 12], "radius": 2.0, "dur": 3.0},
			{"part": "beam", "at": "target", "from": 4, "radius": 1.0, "height": 6.0, "dur": 1.2, "gain": 0.7},
			{"part": "shell", "at": "target", "from": 5, "mode": "hold", "radius": 8.0, "squash": 0.3, "dur": 3.0, "gain": 0.4},
		]},
}
