# BlendStep — smooths the elevation field in a band around every
# region boundary. Without this, two regions with very different
# elevation profiles (a coastal trench ramp vs. a 0.50 mainland
# plateau) meet at a sharp step on the partition line and read as a
# straight wall.
#
# Algorithm: BFS distance from every cell to the nearest cross-region
# neighbour. Cells within `band_cells` get a weighted smoothing pass
# (own + neighbours) with the smoothing weight scaled by closeness to
# the boundary — cells right on the line get nearly full averaging,
# cells at band_cells get a light touch.
#
# Runs in `globals_after`, after every region pipeline has written
# its elevation. Always global scope (no region_cells in ctx) — the
# whole point is to act ACROSS boundaries.
class_name BlendStep
extends WorldgenStep

const PARAMS: Dictionary = {
	# Width of the smoothing band in hex steps from any cross-region edge.
	"band_cells":    { "type": "int",   "default": 3 },
	# Weight of the cell's own elevation at the band's outer edge. Inner
	# edge (distance 0) uses 1 - this.
	"own_weight":    { "type": "float", "default": 0.60 },
	# Number of smoothing passes. More = smoother boundary; 1 is enough
	# in most cases.
	"passes":        { "type": "int",   "default": 1 },
}

func apply(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var region_masks: Dictionary = ctx.get("region_masks", {})
	if region_masks.size() < 2:
		return    # nothing to blend
	var band_cells: int  = int(_param(ctx, "band_cells"))
	var own_weight: float = float(_param(ctx, "own_weight"))
	var passes: int      = int(_param(ctx, "passes"))
	if band_cells <= 0 or passes <= 0:
		return
	# Map every cell to its owning region (-1 if none — shouldn't happen
	# when regions partition the whole map, but defensive).
	var owner: Dictionary = {}    # Vector2i -> String
	for region_id_v: Variant in region_masks:
		var region_id: String = String(region_id_v)
		var mask: Dictionary = region_masks[region_id]
		for coord_v: Variant in mask:
			owner[coord_v] = region_id
	# BFS distance from any cross-region edge (or unowned neighbour).
	var dist: Dictionary = {}     # Vector2i -> int
	var frontier: Array[Vector2i] = []
	for coord: Vector2i in hexmap.coords:
		var my_region: String = String(owner.get(coord, ""))
		var on_edge: bool = false
		for nb: Vector2i in Hex.neighbors(coord):
			if not owner.has(nb):
				continue
			if String(owner[nb]) != my_region:
				on_edge = true
				break
		if on_edge:
			dist[coord] = 0
			frontier.append(coord)
	while not frontier.is_empty():
		var next_frontier: Array[Vector2i] = []
		for coord: Vector2i in frontier:
			var d: int = int(dist[coord])
			if d >= band_cells:
				continue
			for nb: Vector2i in Hex.neighbors(coord):
				if not owner.has(nb):
					continue
				if dist.has(nb):
					continue
				dist[nb] = d + 1
				next_frontier.append(nb)
		frontier = next_frontier
	# Weighted smoothing passes — only inside the band.
	for _p: int in passes:
		var smoothed: Dictionary = {}
		for coord_v: Variant in dist:
			var coord: Vector2i = coord_v
			var d: int = int(dist[coord])
			# Closeness factor: 1 at distance 0, 0 at band_cells.
			var closeness: float = 1.0 - float(d) / float(maxi(band_cells, 1))
			# Own weight ramps from own_weight at the outer edge to a
			# strong-blend value (~ 0.2) at distance 0.
			var w_own: float = lerp(own_weight, 0.2, closeness)
			var nb_sum: float = 0.0
			var nb_count: int = 0
			for nb: Vector2i in Hex.neighbors(coord):
				if not hexmap.elevation.has(nb):
					continue
				nb_sum += float(hexmap.elevation[nb])
				nb_count += 1
			var own: float = float(hexmap.elevation.get(coord, 0.0))
			var nb_avg: float = own if nb_count == 0 else nb_sum / float(nb_count)
			smoothed[coord] = w_own * own + (1.0 - w_own) * nb_avg
		for coord_v: Variant in smoothed:
			hexmap.elevation[coord_v] = float(smoothed[coord_v])
