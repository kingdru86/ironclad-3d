extends RefCounted
## What the sky looks like at a given in-game hour: where the sun is, and the light and background
## colours. Pure arithmetic with no scene access, so it can be tested and reused.

const NIGHT_BACKGROUND := Color("#0b1020")
const DAY_BACKGROUND := Color("#8db7c7")
const TWILIGHT_BACKGROUND := Color("#e0905a")
const NIGHT_LIGHT := Color(0.55, 0.65, 1.0)
const DAY_LIGHT := Color(1.0, 0.97, 0.9)
const TWILIGHT_LIGHT := Color(1.0, 0.62, 0.35)
const NIGHT_ENERGY := 0.12
const DAY_ENERGY := 1.1
const NIGHT_AMBIENT := 0.18
const DAY_AMBIENT := 0.7


## The sky for `hour` (0 to 24) when the sun rises at `sunrise` and sets at `sunset`.
## "light" is 0 at night and 1 in full day; it changes smoothly over the in-game hour either side of
## sunrise and sunset, so dawn and dusk fade rather than switch. Returns:
##   light, sun_pitch and sun_yaw (degrees, for the sun light's rotation), light_energy,
##   light_color, background_color, ambient_energy.
static func sky_at(hour: float, sunrise: float, sunset: float) -> Dictionary:
	var rising := smoothstep(sunrise - 1.0, sunrise + 1.0, hour)
	var setting := 1.0 - smoothstep(sunset - 1.0, sunset + 1.0, hour)
	var light := minf(rising, setting)
	var twilight := 1.0 - absf(2.0 * light - 1.0)
	var path := clampf((hour - sunrise) / maxf(sunset - sunrise, 0.001), 0.0, 1.0)
	# Cosine so the sun skims the horizon at both ends and is highest at noon; the moon is a fixed
	# soft light from the same side the sun last left.
	var pitch := -(8.0 + sin(path * PI) * 62.0) if light > 0.0 else -35.0
	var yaw := lerpf(-90.0, 90.0, path)
	var colour := NIGHT_LIGHT.lerp(DAY_LIGHT, light).lerp(TWILIGHT_LIGHT, twilight * 0.7)
	var background := NIGHT_BACKGROUND.lerp(DAY_BACKGROUND, light).lerp(TWILIGHT_BACKGROUND, twilight * 0.5)
	return {
		"light": light,
		"sun_pitch": pitch,
		"sun_yaw": yaw,
		"light_energy": lerpf(NIGHT_ENERGY, DAY_ENERGY, light),
		"light_color": colour,
		"background_color": background,
		"ambient_energy": lerpf(NIGHT_AMBIENT, DAY_AMBIENT, light),
	}
