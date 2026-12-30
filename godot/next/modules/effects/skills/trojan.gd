extends RefCounted
## Trojan skills for skill.gd: two blades, fast and reckless. Jade, then teal, violet, crimson and
## white-gold as the levels rise.

const GLOW := [Color(0.55, 0.95, 0.7), Color(0.3, 0.9, 0.85), Color(0.65, 0.42, 1.0), Color(1.0, 0.3, 0.35), Color(1.0, 0.93, 0.7)]

const SKILLS := {
	"twin_fang": {"name": "Twin Fang", "levels": ["Twin Fang", "Viper Fang", "Serpent Fang", "Dragon Fang", "Celestial Fang"],
		"glow": GLOW, "impact_s": 0.1, "shake": [0.03, 0.05, 0.07, 0.1, 0.14],
		"parts": [
			{"part": "slash", "roll": 35, "radius": 1.6, "sweep": 140, "width": [0.4, 0.45, 0.5, 0.55, 0.65], "dur": 0.09},
			{"part": "slash", "roll": -35, "mirror": true, "delay": 0.09, "radius": 1.6, "sweep": 140, "width": [0.4, 0.45, 0.5, 0.55, 0.65], "dur": 0.09},
			{"part": "sparks", "at": "target", "delay": 0.09, "count": [10, 14, 18, 24, 30]},
			{"part": "sparks", "at": "target", "delay": 0.18, "count": [10, 14, 18, 24, 30]},
			{"part": "slash", "delay": 0.18, "from": 3, "radius": 2.0, "sweep": 170, "width": 0.5, "dur": 0.1, "whiten": 0.3},
			{"part": "ring", "at": "target", "delay": 0.18, "from": 4, "radius": [0, 0, 0, 2.5, 3.2], "dur": 0.3},
			{"part": "shell", "at": "target", "delay": 0.2, "from": 5, "height": 1.1, "radius": 1.6, "dur": 0.3},
		]},
	"cyclone_blade": {"name": "Cyclone Blade", "levels": ["Whirl", "Cyclone", "Tempest Spin", "Maelstrom", "Blade Storm"],
		"glow": GLOW, "shake": [0.02, 0.03, 0.05, 0.07, 0.1],
		"parts": [
			{"part": "slash", "follow": true, "spin": [1.0, 1.5, 2.0, 2.5, 3.0], "radius": [2.0, 2.2, 2.5, 2.8, 3.2], "width": 0.6, "dur": 1.5, "trail": 200, "height": 1.0},
			{"part": "slash", "follow": true, "from": 3, "spin": [0, 0, 2.0, 2.5, 3.0], "radius": [0, 0, 2.2, 2.5, 2.9], "width": 0.4, "dur": 1.5, "trail": 160, "height": 0.4, "mirror": true},
			{"part": "puffs", "follow": true, "kind": "dust", "shape": "ring", "radius": 1.5, "emit": 1.5, "count": [15, 20, 28, 36, 45], "speed": 2.5, "height": 0.1},
			{"part": "ring", "delay": 1.4, "radius": [3.0, 3.4, 3.8, 4.3, 5.0], "dur": 0.4},
			{"part": "puffs", "follow": true, "from": 4, "shape": "ring", "radius": 2.4, "emit": 1.5, "count": [0, 0, 0, 40, 60], "size": 0.35, "speed": 1.0},
			{"part": "beam", "delay": 1.3, "from": 5, "radius": 1.3, "height": 6.0, "dur": 0.6},
		]},
	"spirit_leap": {"name": "Spirit Leap", "levels": ["Leap", "Spirit Leap", "Phantom Leap", "Sky Leap", "Heaven Leap"],
		"glow": GLOW, "impact_s": 0.45, "shake": [0.04, 0.06, 0.09, 0.13, 0.18],
		"parts": [
			{"part": "dash", "arc": [2.0, 2.5, 3.0, 3.5, 4.5], "dur": 0.45, "lines": [3, 4, 5, 6, 8]},
			{"part": "puffs", "kind": "dust", "count": 10, "speed": 2.0, "height": 0.2},
			{"part": "ring", "at": "target", "delay": 0.45, "radius": [2.0, 2.5, 3.0, 3.5, 4.5], "dur": 0.35},
			{"part": "puffs", "at": "target", "delay": 0.45, "kind": "dust", "count": [12, 16, 20, 26, 34], "speed": 3.0, "height": 0.2},
			{"part": "shell", "at": "target", "delay": 0.45, "radius": [1.0, 1.2, 1.5, 1.8, 2.2], "dur": 0.3, "squash": 0.6},
			{"part": "orbit", "at": "target", "delay": 0.45, "from": 2, "count": [0, 4, 6, 8, 10], "radius": 1.0, "dur": 1.5},
			{"part": "zone", "at": "target", "delay": 0.45, "from": 3, "radius": 2.0, "dur": 1.5, "fill": 0.1},
			{"part": "beam", "at": "target", "delay": 0.45, "from": 5, "radius": 1.0, "height": 6.0, "dur": 0.6},
		]},
	"bloodlust": {"name": "Bloodlust", "levels": ["Fury", "Frenzy", "Bloodlust", "Berserk", "Rampage"],
		"glow": [Color(1.0, 0.4, 0.3), Color(1.0, 0.28, 0.2), Color(0.92, 0.12, 0.15), Color(0.75, 0.05, 0.25), Color(1.0, 0.25, 0.08)],
		"shake": [0, 0.02, 0.04, 0.06, 0.1], "dim": [0, 0, 0.05, 0.12, 0.2],
		"parts": [
			{"part": "ring", "radius": [2.0, 2.5, 3.0, 3.5, 4.5], "dur": 0.4},
			{"part": "puffs", "follow": true, "shape": "ring", "radius": 0.55, "dir": "up", "emit": 2.5, "count": [30, 45, 60, 75, 95], "size": [0.35, 0.4, 0.45, 0.5, 0.6], "speed": 1.5, "rise": 2.0, "height": 0.1},
			{"part": "shell", "mode": "hold", "follow": true, "height": 1.0, "radius": 1.0, "dur": 2.5, "gain": [0.6, 0.7, 0.8, 0.9, 1.0]},
			{"part": "orbit", "follow": true, "from": 3, "count": [0, 0, 5, 7, 9], "radius": 0.9, "dur": 2.5},
			{"part": "puffs", "follow": true, "from": 4, "kind": "smoke", "shape": "ring", "radius": 0.6, "dir": "up", "emit": 2.5, "count": [0, 0, 0, 20, 30], "size": 0.6, "height": 0.2},
			{"part": "glyph", "follow": true, "from": 5, "kind": "sigil", "height": 2.6, "dur": 2.5},
			{"part": "beam", "from": 5, "radius": 1.0, "height": 6.0, "dur": 0.7},
		]},
	"hercules_strike": {"name": "Hercules Strike", "levels": ["Strike", "Heavy Strike", "Hercules Strike", "Titan Strike", "Olympus Strike"],
		"glow": GLOW, "impact_s": 0.24, "shake": [0.08, 0.12, 0.16, 0.22, 0.3], "dim": [0, 0.05, 0.15, 0.25, 0.4],
		"parts": [
			{"part": "slash", "roll": 60, "radius": 2.2, "sweep": 140, "width": [0.6, 0.7, 0.8, 0.9, 1.0], "dur": 0.12, "whiten": 0.2},
			{"part": "slash", "roll": -60, "mirror": true, "delay": 0.12, "radius": 2.2, "sweep": 140, "width": [0.6, 0.7, 0.8, 0.9, 1.0], "dur": 0.12, "whiten": 0.2},
			{"part": "light", "at": "target", "delay": 0.24, "energy": [4, 5, 7, 8, 10]},
			{"part": "shell", "at": "target", "delay": 0.24, "height": 1.1, "radius": [1.5, 2.0, 2.6, 3.2, 4.0], "dur": 0.35},
			{"part": "sparks", "at": "target", "delay": 0.24, "count": [25, 35, 50, 70, 100], "power": 1.3},
			{"part": "ring", "at": "target", "delay": 0.24, "radius": [2.5, 3.0, 3.8, 4.5, 5.5], "dur": 0.4},
			{"part": "cracks", "delay": 0.24, "from": 3, "length": [0, 0, 4.0, 5.0, 6.0]},
			{"part": "beam", "at": "target", "delay": 0.24, "from": 4, "radius": 1.0, "height": 7.0, "dur": 0.6},
			{"part": "slash", "delay": 0.3, "from": 5, "radius": 3.5, "sweep": 200, "width": 1.0, "dur": 0.15, "whiten": 0.4},
		]},
}
