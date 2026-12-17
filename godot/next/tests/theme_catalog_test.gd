extends SceneTree
const Appearance=preload("res://scripts/appearance_service.gd")

func _initialize():
	var appearance=Appearance.new()
	assert(appearance.THEMES.size()==15)
	var expected={"aquarius":["Garnet","9b2335"],"pisces":["Amethyst","a76ce5"],"aries":["Aquamarine","42dcca"],"taurus":["Diamond","dcecff"],"gemini":["Emerald","00c878"],"cancer":["Pearl","f0e5d5"],"leo":["Ruby","e83145"],"virgo":["Peridot","a5c639"],"libra":["Opal","c5dde8"],"scorpio":["Sapphire","2855d9"],"sagittarius":["Topaz","e6a332"],"capricorn":["Turquoise","30b5b0"]}
	assert(appearance.select_header("pisces")==OK)
	for entry in appearance.THEMES:
		assert(appearance.select_theme(entry[0])==OK)
		var d=appearance.definition()
		assert(d.free)
		if expected.has(entry[0]):
			assert(d.gemstone==expected[entry[0]][0]); assert(d.primary.to_html(false)==expected[entry[0]][1])
		for background in ["panel","card","background"]:
			assert(Appearance.contrast(appearance.token("text"),appearance.token(background))>=4.5)
			assert(Appearance.contrast(appearance.token("muted"),appearance.token(background))>=4.5)
		assert(Appearance.contrast(appearance.token("highlight"),appearance.token("panel"))>=4.5)
		assert(Appearance.contrast(appearance.token("on_accent"),d.primary)>=4.5)
		var restored=Appearance.new()
		assert(restored.selected==entry[0]); assert(restored.selected_header=="pisces"); assert(restored.header_definition().id=="pisces")
	assert(appearance.select_header("theme")==OK)
	for id in expected:
		appearance.select_theme(id)
		var texture=load(appearance.header_path())
		assert(texture!=null); assert(float(texture.get_width())/float(texture.get_height())>=2.9)
	assert(appearance.select_theme("not-a-theme")==ERR_INVALID_PARAMETER)
	assert(appearance.select_header("not-a-header")==ERR_INVALID_PARAMETER)
	print("PASS: all 15 themes, official metadata, contrast, free defaults and independent persisted headers")
	quit()
