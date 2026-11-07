# EdgeFalloffStep — pulls elevation down near the map edge, so the sea closes
# the map. `band` is how far in the pull reaches, as a share of the distance
# from the edge to the centre. `depth` is the drop at the very edge.
class_name EdgeFalloffStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"band":  { "type": "float", "default": 0.35 },
	"depth": { "type": "float", "default": 0.60 },
}

func apply(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var band: float = float(_param(ctx, "band"))
	var depth: float = float(_param(ctx, "depth"))
	var half_w: float = maxf(float(hexmap.width - 1) * 0.5, 1.0)
	var half_h: float = maxf(float(hexmap.height - 1) * 0.5, 1.0)
	for coord: Vector2i in hexmap.coords:
		var from_x: float = absf(float(coord.x) - half_w) / half_w
		var from_y: float = absf(float(HexMap.row_of(coord)) - half_h) / half_h
		var inland: float = 1.0 - maxf(from_x, from_y)    # 0 at the edge, 1 at the centre
		var drop: float = depth * (1.0 - smoothstep(0.0, band, inland))
		hexmap.elevation[coord] = maxf(float(hexmap.elevation[coord]) - drop, 0.0)
