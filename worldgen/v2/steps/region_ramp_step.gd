# RegionRampStep — writes a linear elevation ramp across the active
# region: cells at the region BOUNDARY get `at_boundary`, cells at the
# FAR EDGE of the region (the deepest point inside it relative to the
# boundary) get `at_far_edge`. Linear interpolation in between.
#
# Replaces v1's CoastlineStep (which was hardcoded to read LineCutStep's
# line_cut_distances/threshold). This version is partition-agnostic —
# it reads whatever distance field the partition stashed, OR computes
# a fresh BFS distance-from-boundary if no field is present.
#
# Reads (preferred path, when paired with LineCutPartition):
#   • line_cut_distances:  Dict[Vector2i, float]
#   • line_cut_threshold:  float
# Otherwise falls back to BFS layers: distance in hex-steps from any
# cell adjacent to a non-region neighbour.
class_name RegionRampStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"at_boundary":   { "type": "float", "default": 0.42 },
	"at_far_edge":   { "type": "float", "default": 0.04 },
}

func apply(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var region_cells: Dictionary = ctx.get("region_cells", {})
	if region_cells.is_empty():
		return
	var at_b: float = float(_param(ctx, "at_boundary"))
	var at_f: float = float(_param(ctx, "at_far_edge"))
	# Prefer the partition-supplied distance field if present. Looks
	# under the active region's prefix so multiple LineCutPartitions
	# in the same blueprint don't trample each other's data.
	var region_id: String = String(ctx.get("region_id", ""))
	var prefix: String = "line_cut_" + (region_id if region_id != "" else "default") + "_"
	var line_dists: Dictionary = ctx.get(prefix + "distances", {})
	if not line_dists.is_empty():
		_apply_with_line_distances(hexmap, region_cells, line_dists,
			float(ctx.get(prefix + "threshold", 0.0)), at_b, at_f)
		return
	# Fallback: BFS layers from the boundary.
	_apply_with_bfs(hexmap, region_cells, at_b, at_f)

# Uses the signed distance produced by LineCutPartition. Cells at the
# cut (d ≈ threshold) get at_boundary; cells at the extreme (d ≈
# min over region) get at_far_edge.
static func _apply_with_line_distances(hexmap: HexMap, region_cells: Dictionary,
                                        dists: Dictionary, threshold: float,
                                        at_b: float, at_f: float) -> void:
	var min_d: float = INF
	for coord_v: Variant in region_cells:
		var d: float = float(dists.get(coord_v, 0.0))
		if d < min_d:
			min_d = d
	var span: float = threshold - min_d
	if span <= 0.0:
		span = 1.0
	for coord_v: Variant in region_cells:
		var coord: Vector2i = coord_v
		var d: float = float(dists.get(coord, 0.0))
		var t: float = clampf((threshold - d) / span, 0.0, 1.0)
		hexmap.elevation[coord] = lerp(at_b, at_f, t)

# BFS layers — used when the partition didn't supply distances. Layer
# 0 = cells adjacent to a non-region neighbour (or the map edge);
# layers grow inward. The FAR layer is the deepest reachable layer.
static func _apply_with_bfs(hexmap: HexMap, region_cells: Dictionary,
                             at_b: float, at_f: float) -> void:
	var layer: Dictionary = {}    # Vector2i -> int
	var frontier: Array[Vector2i] = []
	for coord_v: Variant in region_cells:
		var coord: Vector2i = coord_v
		var on_boundary: bool = false
		for nb: Vector2i in Hex.neighbors(coord):
			if not region_cells.has(nb):
				on_boundary = true
				break
		if on_boundary:
			layer[coord] = 0
			frontier.append(coord)
	var max_layer: int = 0
	while not frontier.is_empty():
		var next_frontier: Array[Vector2i] = []
		for coord: Vector2i in frontier:
			var l: int = int(layer[coord])
			for nb: Vector2i in Hex.neighbors(coord):
				if not region_cells.has(nb):
					continue
				if layer.has(nb):
					continue
				layer[nb] = l + 1
				if l + 1 > max_layer:
					max_layer = l + 1
				next_frontier.append(nb)
		frontier = next_frontier
	var span: float = float(max(max_layer, 1))
	for coord_v: Variant in region_cells:
		var coord: Vector2i = coord_v
		var t: float = clampf(float(layer.get(coord, 0)) / span, 0.0, 1.0)
		hexmap.elevation[coord] = lerp(at_b, at_f, t)
