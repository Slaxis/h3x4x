# ClimateStep — paints temperature + humidity per hex. Temperature is
# `temp_base + latitude_offset + altitude_lapse`, all in °C. The laser
# `temperature` axis (IR=hot, VIS=temperate, UV=cold) shifts the
# global baseline; the laser `hemisphere` axis decides how the latitude
# gradient is laid out (Norte = pole at top, Trópico = equator at
# centre, Sul = pole at bottom). Humidity rides on its own low-freq
# noise field + a temperature-driven bias.
class_name ClimateStep
extends WorldgenStep

const PARAMS: Dictionary = {
	# IR / VIS / UV
	"temp_base_by_temperature": { "type": "array", "default": [55.0, 35.0, 15.0] },
	"hum_bias_by_temperature":  { "type": "array", "default": [-15.0, 0.0, 15.0] },
	"alt_cooling_coef":         { "type": "float", "default": -20.0 },
	"equator_offset":           { "type": "float", "default": 5.0 },
	"polar_offset":             { "type": "float", "default": -20.0 },
	"hum_noise_freq":           { "type": "float", "default": 0.06 },
}

func apply(hexmap: HexMap, ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	# ctx["laser"] is a typed Selection (Laser). Read axis properties
	# directly; `temperature` is a legacy alias on Laser that maps to
	# `wavelength` (IR/VIS/UV). `hemisphere` isn't typed yet — falls
	# back to int default until Desembarque Selection lands.
	var t_idx: int  = int(ctx["laser"].temperature) if ctx.has("laser") else 1
	var h_idx: int  = int(ctx.get("hemisphere", 1))
	var temp_base_arr: Array = _param(ctx, "temp_base_by_temperature") as Array
	var hum_bias_arr:  Array = _param(ctx, "hum_bias_by_temperature") as Array
	var temp_base: float = float(temp_base_arr[clampi(t_idx, 0, temp_base_arr.size() - 1)])
	var hum_bias:  float = float(hum_bias_arr[clampi(t_idx, 0, hum_bias_arr.size() - 1)])
	var alt_coef:  float = float(_param(ctx, "alt_cooling_coef"))
	var eq_off:    float = float(_param(ctx, "equator_offset"))
	var pol_off:   float = float(_param(ctx, "polar_offset"))
	var hum_noise := FastNoiseLite.new()
	hum_noise.seed = rng.randi()
	hum_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	hum_noise.frequency  = float(_param(ctx, "hum_noise_freq"))
	hum_noise.fractal_octaves = 3
	var height_f: float = maxf(float(hexmap.height), 1.0)
	for coord: Vector2i in hexmap.coords:
		var elev: float = float(hexmap.elevation.get(coord, 0.0))
		var raw_h: float = hum_noise.get_noise_2d(float(coord.x), float(coord.y))
		var hum: float = clampf((raw_h + 1.0) * 50.0 + hum_bias, 0.0, 100.0)
		# Latitude — flat-top hex offset row.
		var row_f: float = float(coord.y) + float(coord.x >> 1)
		var ny: float = clampf(row_f / height_f, 0.0, 1.0)
		var lat_temp: float = _latitude_offset(ny, h_idx, eq_off, pol_off)
		var alt_cooling: float = alt_coef * elev
		var temp: float = clampf(temp_base + lat_temp + alt_cooling, 0.0, 100.0)
		hexmap.temperature[coord] = temp
		hexmap.humidity[coord] = hum

# Latitude → temperature offset per hemisphere choice. The math
# follows the v1 HexMapGen anchoring: the equator carries the warmest
# value (+equator_offset), the poles carry the coldest (polar_offset).
static func _latitude_offset(ny: float, h_idx: int, eq_off: float, pol_off: float) -> float:
	match h_idx:
		0:    # Norte — pole at top, equator at bottom
			return lerpf(pol_off, eq_off, ny)
		1:    # Trópico — equator at centre
			return lerpf(eq_off, 0.0, absf(ny - 0.5) * 2.0)
		_:    # Sul — equator at top, pole at bottom
			return lerpf(eq_off, pol_off, ny)
