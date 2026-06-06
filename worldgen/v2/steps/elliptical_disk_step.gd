# EllipticalDiskStep — writes an elliptical disc of elevation inside
# the active region. The ellipse fits the region's bounding ellipse:
#   • CENTRE   = centroid of region cells
#   • SEMI-AXES = walk-march from centre along the rotation axis ±,
#                 shrunk by `margin_pct` so the disc sits comfortably
#                 inside the region without touching its boundary
#   • ROTATION = random per attempt (or fixed via `rotation_deg`)
#
# Cells inside the disc get `elev_inside`; outside stays unchanged.
# The disc's parameters (centre, semi_major, eccentricity, rotation)
# are stashed in `ctx` so a follow-up `PeaksAtFociStep` can pin its
# foci to THIS ellipse instead of sampling a new one.
#
# Region-scoped — only writes within `ctx["region_cells"]`.
#
# Outputs in ctx (for downstream steps):
#   • ellipse_center:       Vector2
#   • ellipse_semi_major:   float
#   • ellipse_semi_minor:   float
#   • ellipse_eccentricity: float
#   • ellipse_rotation_rad: float
class_name EllipticalDiskStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"elev_inside":   { "type": "float", "default": 0.55 },
	# Shrink factor applied to both semi-axes so the disc keeps a
	# breathing margin from the region boundary. 10 = 10% inside.
	"margin_pct":    { "type": "float", "default": 10.0 },
	# If true, pick a random rotation; otherwise use `rotation_deg`.
	"rotation_random": { "type": "bool",  "default": true },
	"rotation_deg":    { "type": "float", "default": 0.0 },
	# When set, forces the semi-axes ratio (minor / major). Otherwise
	# uses the empirical ratio from the walk-fit. Lower = more
	# elongated ellipse; 1.0 = circle.
	"axis_ratio":      { "type": "float", "default": 0.0 },
	# How to pick the ellipse centre inside the region:
	#   • "centroid" (default) — arithmetic mean of region cells. O(N),
	#       single pass. Naturally tracks the region's bulk; when the
	#       partition shape changes, the centroid moves.
	#   • "interior_pole" — cell that maximises distance to any
	#       boundary (BFS multi-source). Inscribes the largest disc
	#       but for big plateau-rich regions returns a stable point
	#       that doesn't respond to partition shape changes (because
	#       many cells tie at max distance).
	"centre_strategy": { "type": "string", "default": "centroid" },
}

func apply(hexmap: HexMap, ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var region_cells: Dictionary = ctx.get("region_cells", {})
	if region_cells.is_empty():
		return
	# 1. Pick centre. Default = centroid (simple, single pass, naturally
	#    tracks partition shape changes). Use "interior_pole" only when
	#    you need the largest inscribed disc and accept the BFS cost.
	var centre_strategy: String = String(_param(ctx, "centre_strategy")).to_lower()
	var centre: Vector2
	if centre_strategy == "interior_pole":
		centre = _interior_pole(hexmap, region_cells)
	else:
		centre = _centroid(region_cells)
	# 2. Pick rotation.
	var rot_rad: float = 0.0
	if bool(_param(ctx, "rotation_random")):
		rot_rad = rng.randf_range(0.0, TAU)
	else:
		rot_rad = deg_to_rad(float(_param(ctx, "rotation_deg")))
	# 3. Walk-fit semi-axes: max reach along each axis before exiting
	#    the region, then shrink by margin.
	var margin: float = clampf(float(_param(ctx, "margin_pct")) / 100.0, 0.0, 0.9)
	var safety: float = 1.0 - margin
	var dir_x: float = cos(rot_rad)
	var dir_y: float = sin(rot_rad)
	var ortho_x: float = -dir_y
	var ortho_y: float =  dir_x
	var a_fwd: float = _walk_until_out(hexmap, region_cells, centre,  dir_x,  dir_y)
	var a_bwd: float = _walk_until_out(hexmap, region_cells, centre, -dir_x, -dir_y)
	var b_fwd: float = _walk_until_out(hexmap, region_cells, centre,  ortho_x,  ortho_y)
	var b_bwd: float = _walk_until_out(hexmap, region_cells, centre, -ortho_x, -ortho_y)
	# Walk-fit limits (max we can extend before crossing out of region).
	var walk_major: float = minf(a_fwd, a_bwd) * safety
	var walk_minor: float = minf(b_fwd, b_bwd) * safety
	var semi_major: float = walk_major
	var semi_minor: float = walk_minor
	# 4. Optional axis ratio override — but never exceed walk-fit on
	#    either axis. If forcing `minor = major * ratio` would push minor
	#    past `walk_minor`, shrink major to keep the ratio AND fit.
	var ratio_override: float = float(_param(ctx, "axis_ratio"))
	if ratio_override > 0.0 and ratio_override <= 1.0:
		# Candidate A: max-out major; minor = major * ratio.
		var cand_major: float = walk_major
		var cand_minor: float = cand_major * ratio_override
		# If that overflows the minor walk-fit, cap minor and recompute major.
		if cand_minor > walk_minor:
			cand_minor = walk_minor
			cand_major = walk_minor / ratio_override
		# Both candidates now respect walk_major AND walk_minor.
		semi_major = cand_major
		semi_minor = cand_minor
	# Guard against degenerate ellipses.
	if semi_major <= 0.5 or semi_minor <= 0.5:
		return
	# Make sure major ≥ minor so foci sit on the major axis.
	if semi_minor > semi_major:
		var tmp: float = semi_major
		semi_major = semi_minor
		semi_minor = tmp
		rot_rad += PI * 0.5    # rotate 90° so the major axis is the longer one
	# 5. Eccentricity from the ratio.
	var ratio: float = clampf(semi_minor / semi_major, 0.0, 1.0)
	var eccentricity: float = sqrt(1.0 - ratio * ratio)
	# 6. Paint cells inside the ellipse. Use rotated coordinates.
	var elev_inside: float = float(_param(ctx, "elev_inside"))
	var cos_t: float = cos(rot_rad)
	var sin_t: float = sin(rot_rad)
	var a2: float = semi_major * semi_major
	var b2: float = semi_minor * semi_minor
	for coord_v: Variant in region_cells:
		var coord: Vector2i = coord_v
		var dx: float = float(coord.x) - centre.x
		var dy: float = float(coord.y) - centre.y
		# Rotate point INTO ellipse's local frame.
		var xr: float =  dx * cos_t + dy * sin_t
		var yr: float = -dx * sin_t + dy * cos_t
		if (xr * xr) / a2 + (yr * yr) / b2 <= 1.0:
			var current: float = float(hexmap.elevation.get(coord, 0.0))
			if elev_inside > current:
				hexmap.elevation[coord] = elev_inside
	# 7. Stash ellipse params for follow-up steps (PeaksAtFociStep).
	ctx["ellipse_center"]       = centre
	ctx["ellipse_semi_major"]   = semi_major
	ctx["ellipse_semi_minor"]   = semi_minor
	ctx["ellipse_eccentricity"] = eccentricity
	ctx["ellipse_rotation_rad"] = rot_rad
	Log.log(EllipticalDiskStep, "info",
		("        ellipse: centre=(%.1f,%.1f) (%s) major=%.1f minor=%.1f rot=%.0f° ecc=%.2f (walks: maj %.1f / min %.1f)"
			% [centre.x, centre.y, centre_strategy, semi_major, semi_minor,
			   rad_to_deg(rot_rad), eccentricity, walk_major, walk_minor]))

static func _centroid(region_cells: Dictionary) -> Vector2:
	var sum_x: float = 0.0
	var sum_y: float = 0.0
	var count: int = 0
	for coord_v: Variant in region_cells:
		var coord: Vector2i = coord_v
		sum_x += float(coord.x)
		sum_y += float(coord.y)
		count += 1
	if count == 0:
		return Vector2.ZERO
	return Vector2(sum_x / count, sum_y / count)

# Interior pole — multi-source BFS from every cell on the region's
# boundary (cells with at least one neighbour OUTSIDE the region or
# off-map). Each region cell's distance is the number of hex steps to
# the nearest boundary.
#
# When MANY cells share the same maximum distance (a typical case for
# large, blocky regions — they have a whole "plateau" of equidistant
# inner cells), returning the first-encountered one is arbitrary and
# stable in a misleading way: changing the region's shape may not
# change the first-encountered cell. We compute the CENTROID of the
# entire max-distance plateau instead — geometrically central and
# stable under boundary changes.
#
# O(N) where N = region_cells.size(). Runs once per step instance.
static func _interior_pole(_hexmap: HexMap, region_cells: Dictionary) -> Vector2:
	if region_cells.is_empty():
		return Vector2.ZERO
	# Seed frontier with every boundary cell (distance 0).
	var dist: Dictionary = {}    # Vector2i -> int
	var frontier: Array[Vector2i] = []
	# Cells whose at least one neighbour is OUTSIDE the region are
	# boundary. This naturally includes map-edge cells (their off-map
	# neighbours aren't in region_cells either). The earlier
	# `coord.x == 0 / coord.y == 0` extra check was wrong for axial
	# offset hexes: a cell at axial y=0 is mid-map visually, not on
	# the border.
	for coord_v: Variant in region_cells:
		var coord: Vector2i = coord_v
		var on_edge: bool = false
		for nb: Vector2i in Hex.neighbors(coord):
			if not region_cells.has(nb):
				on_edge = true
				break
		if on_edge:
			dist[coord] = 0
			frontier.append(coord)
	# BFS layer by layer. Tracks the maximum distance reached.
	var best_dist: int = 0
	while not frontier.is_empty():
		var next_frontier: Array[Vector2i] = []
		for coord: Vector2i in frontier:
			var d: int = int(dist[coord])
			for nb: Vector2i in Hex.neighbors(coord):
				if not region_cells.has(nb):
					continue
				if dist.has(nb):
					continue
				dist[nb] = d + 1
				if d + 1 > best_dist:
					best_dist = d + 1
				next_frontier.append(nb)
		frontier = next_frontier
	# Centroid of every cell that hit max_dist — the geometric centre
	# of the inner plateau. Stable under shape changes.
	var sum_x: float = 0.0
	var sum_y: float = 0.0
	var count: int = 0
	for coord_v: Variant in dist:
		if int(dist[coord_v]) == best_dist:
			var coord: Vector2i = coord_v
			sum_x += float(coord.x)
			sum_y += float(coord.y)
			count += 1
	if count == 0:
		return Vector2.ZERO
	return Vector2(sum_x / count, sum_y / count)

static func _walk_until_out(hexmap: HexMap, region_cells: Dictionary,
                             start: Vector2, dx: float, dy: float) -> float:
	# Region membership is the authoritative test. We DON'T check px/py
	# against [0, width)×[0, height) — hex coords are axial offset, so
	# valid axial y can be negative (e.g. (220, -100) is a real cell on
	# a 224×112 map). The region_cells dictionary already excludes any
	# coord not in the region, including off-map ones.
	var step: float = 1.0
	var d: float = step
	var max_iter: int = maxi(hexmap.width, hexmap.height) * 2
	for _i: int in max_iter:
		var px: int = int(round(start.x + dx * d))
		var py: int = int(round(start.y + dy * d))
		var coord := Vector2i(px, py)
		if not region_cells.has(coord):
			return d
		d += step
	return d
