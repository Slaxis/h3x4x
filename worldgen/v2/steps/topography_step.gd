# TopographyStep — derives a cap (peak / round / plateau / flat) per
# coord from elevation. Thresholds match the v1 Sugar Loaf values by
# default but can be tuned per blueprint. Water cells stay `flat`.
class_name TopographyStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"peak_threshold":    { "type": "float", "default": 0.78 },
	"hill_threshold":    { "type": "float", "default": 0.60 },
	"plateau_threshold": { "type": "float", "default": 0.45 },
}

func apply(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var peak_t:    float = float(_param(ctx, "peak_threshold"))
	var hill_t:    float = float(_param(ctx, "hill_threshold"))
	var plateau_t: float = float(_param(ctx, "plateau_threshold"))
	for coord: Vector2i in hexmap.coords:
		var elev: float = float(hexmap.elevation.get(coord, 0.0))
		var is_land: bool = hexmap.land.get(coord, false)
		var topo: String
		if not is_land:
			topo = "flat"
		elif elev > peak_t:
			topo = "peak"
		elif elev > hill_t:
			topo = "round"
		elif elev > plateau_t:
			topo = "plateau"
		else:
			topo = "flat"
		hexmap.topography[coord] = topo
