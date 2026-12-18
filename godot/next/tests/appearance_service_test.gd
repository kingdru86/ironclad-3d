extends SceneTree

const AppearanceServiceType=preload("res://scripts/appearance_service.gd")

func _initialize():
	var appearance=AppearanceServiceType.new()
	var expected=["aries","taurus","gemini","cancer","leo","virgo","libra","scorpio","sagittarius","capricorn","aquarius","pisces"]
	assert(appearance.THEMES.size()==15)
	for theme_id in expected:
		assert(appearance.select_theme(theme_id)==OK)
		var path=appearance.header_path()
		assert(path.contains(theme_id))
		assert(ResourceLoader.exists(path))
		assert(load(path)!=null)
	# Headers are independent of the interface theme: choosing one changes only the artwork.
	assert(appearance.select_theme("aries")==OK)
	assert(appearance.select_header("pisces")==OK)
	assert(appearance.header_path().contains("pisces") and appearance.selected=="aries")
	assert(appearance.select_header("theme")==OK and appearance.header_path().contains("aries"))
	assert(appearance.select_header("not-a-header")!=OK)
	assert(appearance.selected_header=="theme")
	assert(appearance.select_theme("system")==OK)
	print("Zodiac header theme contract OK (12/12)")
	quit()
