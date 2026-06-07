# LineCutPartition — partitions the map by an angled line. Returns the
# cells on the SMALLER side of the cut (the `outer_ratio` fraction by
# area). The complement is what land/inner blueprints typically pair
# with via ComplementPartition.
#
# Area split is by QUANTILE on the projected distance to the line's
# normal — guarantees the exact `outer_ratio` fraction regardless of
# what angle / noise are chosen. The boundary itself can be perturbed
# by perlin noise; the quantile preserves area, only the SHAPE of the
# boundary serpentines.
#
# Outputs alongside the returned mask (stashed in ctx so downstream
# steps in this region's pipeline — like RegionRampStep — can read
# them):
#   • line_cut_distances:        Dict[Vector2i, float] — signed distance
#                                  of each cell from the cut line
#                                  (negative on the cut side, positive
#                                  on the complement side, with noise
#                                  already mixed in)
#   • line_cut_threshold:        float — distance at the cut boundary
#   • line_cut_normal:           Vector2 — direction perpendicular to
#                                  the cut, pointing AWAY from the
#                                  outer side (into the complement)
#   • line_cut_outer_ratio_actual: float — empirical outer area / total
class_name LineCutPartition
extends RegionPartition

const PARAMS: Dictionary = {
	"outer_ratio":            { "type": "float", "default": 0.382 },
	"angle_deg":              { "type": "float", "default": 0.0 },
	"angle_deg_by_intensity": { "type": "array", "default": [] },
	# When set (size 2: [min, max]), sorteia o ângulo aleatoriamente em
	# graus dentro do range, com rng do attempt. Tem PRECEDÊNCIA sobre
	# `angle_deg_by_intensity` e `angle_deg`. Injeta variabilidade na
	# própria region partition entre attempts — não só na elipse.
	"angle_deg_range":        { "type": "array", "default": [] },
	# Coastline irregularity — perlin noise on the projected distance
	# before the quantile sort.
	#   noise = { "amp": float, "freq": float, "octaves": int }
	# Omit (or set amp = 0) for a perfectly straight cut.
	"noise":                  { "type": "dict",  "default": {} },
	# Sub-partition: when set, cuts only within this previously declared
	# region's cells instead of the whole map. Quantile is computed over
	# the sub-set, so `outer_ratio` is a fraction OF THE PARENT region.
	# E.g. `within: "inner"` with `outer_ratio: 0.40` → 40% of inner
	# becomes this region's mask. Useful for nested splits (Pão de
	# Açúcar's two-island layout inside a larger landmass).
	"within":                 { "type": "string", "default": "" },
}

func partition(hexmap: HexMap, ctx: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var outer_ratio: float = clampf(float(_param(ctx, "outer_ratio")), 0.0, 1.0)
	var angle_deg: float = _resolve_angle(ctx, rng)
	var angle_rad: float = deg_to_rad(angle_deg)
	# Normal rotated 90° from the line direction: θ + 90° → (-sin θ, cos θ).
	var nx: float = -sin(angle_rad)
	var ny: float =  cos(angle_rad)
	var noise_cfg: Dictionary = _param(ctx, "noise") as Dictionary
	var noise_amp: float = float(noise_cfg.get("amp", 0.0))
	var noise: FastNoiseLite = null
	if noise_amp > 0.0:
		noise = FastNoiseLite.new()
		noise.seed = rng.randi()
		noise.noise_type = FastNoiseLite.TYPE_PERLIN
		noise.frequency = float(noise_cfg.get("freq", 0.10))
		noise.fractal_octaves = int(noise_cfg.get("octaves", 3))
	# Resolve source cells: full map by default, or a parent region's
	# mask when `within` is set (sub-partition mode).
	var source_cells: Array = hexmap.coords
	var within: String = String(_param(ctx, "within"))
	if within != "":
		var region_masks: Dictionary = ctx.get("region_masks", {})
		if not region_masks.has(within):
			push_error("LineCutPartition: within='%s' not found in region_masks (declare it BEFORE this region)" % within)
			return {}
		source_cells = (region_masks[within] as Dictionary).keys()
	# Project + sort by quantile. Smallest projections land on the
	# "outer" side; the lowest `outer_ratio` fraction becomes the mask.
	var dists: Dictionary = {}
	var sorted: Array = []
	for coord_v: Variant in source_cells:
		var coord: Vector2i = coord_v
		var d: float = nx * float(coord.x) + ny * float(coord.y)
		if noise != null:
			d += noise.get_noise_2d(float(coord.x), float(coord.y)) * noise_amp
		dists[coord] = d
		sorted.append({ "coord": coord, "d": d })
	sorted.sort_custom(func(a, b): return float(a["d"]) < float(b["d"]))
	var cut_idx: int = clampi(int(round(float(sorted.size()) * outer_ratio)), 0, sorted.size())
	var threshold: float = sorted[cut_idx - 1]["d"] if cut_idx > 0 else sorted[0]["d"]
	var mask: Dictionary = {}
	for i: int in cut_idx:
		mask[sorted[i]["coord"]] = true
	# Stash auxiliary fields PREFIXED by region_id so multiple
	# LineCutPartitions in the same blueprint don't overwrite each
	# other. RegionRampStep + OuterAreaInRange read these keys from
	# the active region's scope.
	var region_id: String = String(ctx.get("region_id", ""))
	var prefix: String = "line_cut_" + (region_id if region_id != "" else "default") + "_"
	var ratio_actual: float = float(cut_idx) / float(maxi(sorted.size(), 1))
	ctx[prefix + "distances"]          = dists
	ctx[prefix + "threshold"]          = threshold
	ctx[prefix + "normal"]             = Vector2(nx, ny)
	ctx[prefix + "outer_ratio_actual"] = ratio_actual
	Log.log(LineCutPartition, "info",
		"        line_cut[%s]: angle=%.0f° outer_ratio=%.3f (target=%.3f) noise_amp=%.1f" % [
			region_id, angle_deg, ratio_actual, outer_ratio, noise_amp])
	return mask

func _resolve_angle(ctx: Dictionary, rng: RandomNumberGenerator) -> float:
	# Precedence: angle_deg_range (random per attempt) → angle_deg_by_intensity
	# (laser-driven) → angle_deg (fixed).
	var range_cfg: Array = _param(ctx, "angle_deg_range") as Array
	if range_cfg.size() == 2:
		return rng.randf_range(float(range_cfg[0]), float(range_cfg[1]))
	var by_intensity: Array = _param(ctx, "angle_deg_by_intensity") as Array
	if by_intensity.size() == 3:
		# ctx["laser"] is a Selection (typed Laser) — read via property access.
		var intensity: int = int(ctx["laser"].intensity) if ctx.has("laser") else 0
		return float(by_intensity[clampi(intensity, 0, 2)])
	return float(_param(ctx, "angle_deg"))
