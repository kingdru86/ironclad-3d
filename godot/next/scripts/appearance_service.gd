extends RefCounted
# Cosmetic only. No account or gameplay authority.
const PREFS = "user://ironclad_appearance.cfg"
const THEMES = [["system","System",""],["dark","Dark","#c6a46a"],["light","Light","#92703a"],["aries","Aries — Aquamarine","#42dcca"],["taurus","Taurus — Diamond","#dcecff"],["gemini","Gemini — Emerald","#00c878"],["cancer","Cancer — Alexandrite","#ad69dd"],["leo","Leo — Ruby","#e83145"],["virgo","Virgo — Peridot","#a5c639"],["libra","Libra — Sapphire","#649eff"],["scorpio","Scorpio — Tourmaline","#e85b98"],["sagittarius","Sagittarius — Topaz","#e6a332"],["capricorn","Capricorn — Tanzanite","#8270ed"],["aquarius","Aquarius — Garnet","#d65b79"],["pisces","Pisces — Amethyst","#a76ce5"]]
var selected := "system"
func _init():
	var cfg := ConfigFile.new()
	if cfg.load(PREFS) == OK:
		var saved := str(cfg.get_value("appearance", "theme", "system"))
		for entry in THEMES:
			if entry[0] == saved:
				selected = saved
func select_theme(id: String) -> Error:
	for entry in THEMES:
		if entry[0] == id:
			var cfg := ConfigFile.new()
			cfg.load(PREFS)
			cfg.set_value("appearance", "theme", id)
			var result := cfg.save(PREFS)
			if result == OK:
				selected = id
			return result
	return ERR_INVALID_PARAMETER
func resolved() -> String:
	if selected == "system":
		return "dark" if DisplayServer.is_dark_mode_supported() and DisplayServer.is_dark_mode() else ("light" if DisplayServer.is_dark_mode_supported() else "dark")
	return selected
func accent() -> Color:
	for entry in THEMES:
		if entry[0] == resolved():
			return Color(entry[2])
	return Color("#c6a46a")
func color_for(value: String) -> Color:
	var original := Color(value)
	var key := value.to_lower()
	var light := resolved() == "light"
	var result := original
	if key in ["#ffe2a0","#ffe19a","#d9a957","#75e5d5","#ffcf88"]:
		result = accent()
	elif key in ["#081f2bf7","#0d2437ee","#123444","#1b2935","#0e2a38","#17232d"]:
		result = Color("#f5efe5") if light else Color("#131b21").lerp(accent(), 0.035)
	elif key in ["#274f60","#436474","#3f5968","#455763"]:
		result = accent().lerp(Color("#d6cbb8") if light else Color("#131b21"), 0.65)
	elif key in ["#28647d","#28576b"]:
		result = accent().lerp(Color("#ffffff") if light else Color("#131b21"), 0.72)
	elif key in ["#f2f5f3","#c6d5dc","#9eb6c0"]:
		result = Color("#30291e") if light else original
	result.a = original.a
	return result
func header_path() -> String:
	var id := resolved()
	if id in ["dark","light"]:
		id = "harbor"
	return "res://assets/headers/%s.webp" % id
