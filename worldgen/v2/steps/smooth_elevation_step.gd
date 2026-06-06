# SmoothElevationStep — relaxation pass over the elevation field.
# Softens the noise into graded slopes before sea-level is picked,
# so the land ratio still respects the target via the percentile cut
# downstream. Same algorithm as v1 HexMapGen's smoothing loop.
class_name SmoothElevationStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"passes": { "type": "int",   "default": 2 },
	"own_w":  { "type": "float", "default": 0.60 },
	"nb_w":   { "type": "float", "default": 0.40 },
}

func apply(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var passes: int   = int(_param(ctx, "passes"))
	var own_w: float  = float(_param(ctx, "own_w"))
	var nb_w: float   = float(_param(ctx, "nb_w"))
	for _p: int in passes:
		var smoothed: Dictionary = {}
		for coord: Vector2i in hexmap.coords:
			var nb_sum: float = 0.0
			var nb_count: int = 0
			for nb: Vector2i in Hex.neighbors(coord):
				if hexmap.elevation.has(nb):
					nb_sum += float(hexmap.elevation[nb])
					nb_count += 1
			var own: float = float(hexmap.elevation.get(coord, 0.0))
			var nb_avg: float = own if nb_count == 0 else nb_sum / float(nb_count)
			smoothed[coord] = own_w * own + nb_w * nb_avg
		for coord: Vector2i in hexmap.coords:
			hexmap.elevation[coord] = float(smoothed[coord])
