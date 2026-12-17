extends RefCounted
signal changed
const PREFS="user://ironclad_appearance.cfg"
const Definition=preload("res://scripts/ui_theme_definition.gd")
var THEMES:Array=[]
var definitions:Dictionary={}
var selected:="system"
var selected_header:="theme"
## 0.0 = Auto (from screen size and OS scaling); otherwise a fixed multiplier.
const UI_SCALES:Array=[0.0,1.0,1.25,1.5,1.75,2.0,2.5]
var ui_scale:=0.0

func _init():
	var catalog="res://modules/zodiac-themes/catalog.json"
	if FileAccess.file_exists(catalog):
		var paths=JSON.parse_string(FileAccess.get_file_as_string(catalog))
		if paths is Array:
			for path in paths:
				if ResourceLoader.exists(str(path)):
					var d=load(str(path))
					if d is Resource: definitions[d.id]=d
	if definitions.is_empty():
		for id in ["system","dark","light"]:
			var fallback=Definition.new(); fallback.id=id; fallback.label=id.capitalize(); definitions[id]=fallback
	for id in definitions:
		var d=definitions[id]
		THEMES.append([id,d.label+(" — "+d.gemstone if not d.gemstone.is_empty() else ""),d.primary.to_html()])
	var cfg=ConfigFile.new()
	if cfg.load(PREFS)==OK:
		var saved=str(cfg.get_value("appearance","theme","system"))
		if definitions.has(saved): selected=saved
		var header=str(cfg.get_value("appearance","header","theme"))
		if header=="theme" or definitions.has(header): selected_header=header
		var saved_scale=float(cfg.get_value("appearance","ui_scale",0.0))
		if UI_SCALES.has(saved_scale): ui_scale=saved_scale

func select_theme(id:String) -> Error:
	if not definitions.has(id): return ERR_INVALID_PARAMETER
	var before=selected; selected=id
	var error=_save()
	if error!=OK: selected=before
	else: changed.emit()
	return error

func select_header(id:String) -> Error:
	if id!="theme" and (not definitions.has(id) or definitions[id].gemstone.is_empty()): return ERR_INVALID_PARAMETER
	var before=selected_header; selected_header=id
	var error=_save()
	if error!=OK: selected_header=before
	else: changed.emit()
	return error

func select_ui_scale(value:float) -> Error:
	if not UI_SCALES.has(value): return ERR_INVALID_PARAMETER
	var before=ui_scale; ui_scale=value
	var error=_save()
	if error!=OK: ui_scale=before
	else: changed.emit()
	return error

## Multiplier applied to the whole interface. Auto follows the shorter screen side
## (so phones in portrait and ultrawide monitors both stay readable) and OS scaling.
func effective_ui_scale(pixels:Vector2) -> float:
	if ui_scale>0.0: return ui_scale
	var auto_scale=maxf(DisplayServer.screen_get_scale(),minf(pixels.x,pixels.y)/800.0)
	return clampf(snappedf(auto_scale,0.25),1.0,3.0)

func _save() -> Error:
	var cfg=ConfigFile.new(); cfg.load(PREFS)
	cfg.set_value("appearance","theme",selected); cfg.set_value("appearance","header",selected_header); cfg.set_value("appearance","ui_scale",ui_scale)
	return cfg.save(PREFS)

func resolved() -> String:
	if selected=="system": return "light" if DisplayServer.is_dark_mode_supported() and not DisplayServer.is_dark_mode() else "dark"
	return selected

func definition(): return definitions.get(resolved(),definitions.values()[0])
func accent() -> Color: return definition().primary
func token(key:String) -> Color:
	var d=definition()
	if key=="selected_navigation" and resolved()!="light": return d.panel.lerp(d.primary,0.16).lerp(d.secondary,0.025)
	if key=="border" and resolved()!="light": return d.border.lerp(d.secondary,0.14)
	if key=="on_accent": return Color.BLACK if contrast(d.primary,Color.BLACK)>=contrast(d.primary,Color.WHITE) else Color.WHITE
	if key=="highlight":
		var color:Color=d.primary
		for step in range(21):
			if contrast(color,d.panel)>=4.5 and contrast(color,d.card)>=4.5: return color
			color=d.primary.lerp(d.text,float(step+1)/21.0)
		return d.text
	return d.get(key) if d.get(key) is Color else d.text

func color_for(value:String) -> Color:
	var original=Color(value); var key=value.to_lower(); var result=original
	if key in ["#ffe2a0","#ffe19a","#d9a957","#75e5d5","#ffcf88"]: result=token("highlight")
	elif key in ["#081f2bf7","#0d2437ee","#123444","#0e2a38","#17232d"]: result=token("panel")
	elif key=="#1b2935": result=token("card")
	elif key in ["#274f60","#436474","#3f5968","#455763"]: result=token("border")
	elif key in ["#28647d","#28576b"]: result=token("button")
	elif key in ["#f2f5f3","#c6d5dc"]: result=token("text")
	elif key=="#9eb6c0": result=token("muted")
	result.a=original.a
	return result

func header_definition():
	var id=resolved() if selected_header=="theme" else selected_header
	if id in ["dark","light","system"]: id="aries"
	return definitions.get(id,definition())

func header_path() -> String:
	var d=header_definition()
	if d.header_art!="res://assets/headers/"+d.id+".webp": return d.header_art
	var banner="res://modules/zodiac-themes/artwork/banners/"+d.id+".png"
	if ResourceLoader.exists(banner): return banner
	var corrected="res://modules/zodiac-themes/artwork/"+d.id+".png"
	return corrected if ResourceLoader.exists(corrected) else d.header_art

static func luminance(color:Color) -> float:
	var value=0.0
	for pair in [[color.r,0.2126],[color.g,0.7152],[color.b,0.0722]]:
		var channel=float(pair[0]); value+=(channel/12.92 if channel<=0.04045 else pow((channel+0.055)/1.055,2.4))*float(pair[1])
	return value

static func contrast(first:Color,second:Color) -> float:
	var a=luminance(first); var b=luminance(second)
	return (maxf(a,b)+0.05)/(minf(a,b)+0.05)
