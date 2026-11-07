# ClimateStep — paints temperature and humidity per hex. Temperature is
# `temp_base + latitude offset + altitude cooling`. `hemisphere` lays out the
# latitude gradient: 0 pole at the top, 1 equator at the centre, 2 pole at the
# bottom. Humidity rides on its own low-frequency noise plus `hum_bias`.
class_name ClimateStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"temp_base":        { "type": "float", "default": 35.0 },
	"hum_bias":         { "type": "float", "default": 0.0 },
	"alt_cooling_coef": { "type": "float", "default": -20.0 },
	"equator_offset":   { "type": "float", "default": 5.0 },
	"polar_offset":     { "type": "float", "default": -20.0 },
	"hum_noise_waves":  { "type": "float", "default": 8.0 },
	"hemisphere":       { "type": "int",   "default": 1 },
}

func apply(hexmap: HexMap, ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var temp_base: float = float(_param(ctx, "temp_base"))
	var hum_bias: float = float(_param(ctx, "hum_bias"))
	var alt_coef: float = float(_param(ctx, "alt_cooling_coef"))
	var eq_off: float = float(_param(ctx, "equator_offset"))
	var pol_off: float = float(_param(ctx, "polar_offset"))
	var hemisphere: int = int(_param(ctx, "hemisphere"))
	var hum_noise := FastNoiseLite.new()
	hum_noise.seed = rng.randi()
	hum_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	hum_noise.frequency = float(_param(ctx, "hum_noise_waves")) / float(hexmap.width)
	hum_noise.fractal_octaves = 3
	var height_f: float = maxf(float(hexmap.height), 1.0)
	for coord: Vector2i in hexmap.coords:
		var row: int = HexMap.row_of(coord)
		var raw_h: float = hum_noise.get_noise_2d(float(coord.x), float(row))
		hexmap.humidity[coord] = clampf((raw_h + 1.0) * 50.0 + hum_bias, 0.0, 100.0)
		var ny: float = clampf(float(row) / height_f, 0.0, 1.0)
		var lat_temp: float = _latitude_offset(ny, hemisphere, eq_off, pol_off)
		var alt_cooling: float = alt_coef * float(hexmap.elevation.get(coord, 0.0))
		hexmap.temperature[coord] = clampf(temp_base + lat_temp + alt_cooling, 0.0, 100.0)

# The equator carries the warmest value, the poles the coldest.
static func _latitude_offset(ny: float, hemisphere: int, eq_off: float, pol_off: float) -> float:
	match hemisphere:
		0:
			return lerpf(pol_off, eq_off, ny)
		1:
			return lerpf(eq_off, 0.0, absf(ny - 0.5) * 2.0)
		_:
			return lerpf(eq_off, pol_off, ny)
