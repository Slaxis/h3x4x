# LandWaterStep — splits land from water with a percentile cut of the
# elevation, so `land_ratio` of the map is land whatever the noise did. Runs
# after every step that shapes the elevation.
class_name LandWaterStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"land_ratio": { "type": "float", "default": 0.45 },
}

func apply(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var land_ratio: float = float(_param(ctx, "land_ratio"))
	hexmap.sea_level = _percentile(hexmap.elevation.values(), 1.0 - land_ratio)
	for coord: Vector2i in hexmap.coords:
		hexmap.land[coord] = float(hexmap.elevation[coord]) >= hexmap.sea_level
		hexmap.island_of[coord] = -1

static func _percentile(values: Array, p: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array = values.duplicate()
	sorted.sort()
	var idx: int = clampi(int(round(float(sorted.size() - 1) * clampf(p, 0.0, 1.0))), 0, sorted.size() - 1)
	return float(sorted[idx])
