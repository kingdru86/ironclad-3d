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
	assert(appearance.select_theme("system")==OK)
	# Interface scale: Auto grows with screen size, fixed values win, invalid values are refused.
	assert(appearance.select_ui_scale(0.0)==OK)
	assert(appearance.effective_ui_scale(Vector2(1280,720))>=1.0)
	assert(appearance.effective_ui_scale(Vector2(3840,2160))>appearance.effective_ui_scale(Vector2(1280,720)))
	assert(appearance.effective_ui_scale(Vector2(3840,2160))<=3.0)
	assert(appearance.select_ui_scale(1.5)==OK)
	assert(is_equal_approx(appearance.effective_ui_scale(Vector2(3840,2160)),1.5))
	assert(appearance.select_ui_scale(7.0)==ERR_INVALID_PARAMETER)
	assert(is_equal_approx(appearance.ui_scale,1.5))
	assert(appearance.select_ui_scale(0.0)==OK)
	print("Interface scale contract OK")
	print("Zodiac header theme contract OK (12/12)")
	quit()
