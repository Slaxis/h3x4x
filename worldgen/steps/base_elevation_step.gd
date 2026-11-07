# BaseElevationStep — fills hexmap.elevation with a baseline plus fractal
# noise. The noise decides where the relief goes; `EdgeFalloffStep` and the
# percentile cut in `LandWaterStep` turn it into a coast.
#
# `noise_waves` counts noise wavelengths across the map width, so one
# blueprint gives the same shape of world at any size.
class_name BaseElevationStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"base":          { "type": "float", "default": 0.50 },
	"noise_amp":     { "type": "float", "default": 0.80 },
	"noise_waves":   { "type": "float", "default": 5.0 },
	"noise_octaves": { "type": "int",   "default": 4 },
}

func apply(hexmap: HexMap, ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var base: float = float(_param(ctx, "base"))
	var amp: float = float(_param(ctx, "noise_amp"))
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = float(_param(ctx, "noise_waves")) / float(hexmap.width)
	noise.fractal_octaves = int(_param(ctx, "noise_octaves"))
	for coord: Vector2i in hexmap.coords:
		# Column and row, not the axial pair: axial coordinates shear the
		# rectangle, which would stretch the relief along a diagonal.
		var n: float = noise.get_noise_2d(float(coord.x), float(HexMap.row_of(coord)))
		hexmap.elevation[coord] = clampf(base + n * amp, 0.0, 1.0)
