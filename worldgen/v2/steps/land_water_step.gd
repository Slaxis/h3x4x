# LandWaterStep — marks `hexmap.land[coord]` for every cell. Always
# runs in `globals_after` scope (it needs the FINAL elevation field
# after every region's pipeline and any blending). Three modes:
#
#   • source: "region_masks"  (default) — land = cells NOT in any of
#                              the `water_regions` masks. Deterministic.
#                              The shape function decided the coast;
#                              this step just reads the mask. Pair with
#                              the v2 region composition model.
#                              sea_level is set to `sea_level_fallback`
#                              (typically RegionRampStep.at_boundary).
#
#   • source: "elevation"     — land = elev >= sea_level, where
#                                sea_level = sea_level_fallback. Used
#                                when noise/depressions inside a region
#                                should naturally turn cells into water
#                                without rewriting masks (FloodPockets
#                                pull elevation down and this picks
#                                them up).
#
#   • source: "percentile"    — legacy. Picks sea_level so `land_ratio`
#                                of cells land at or above. For
#                                blueprints with no shape function.
class_name LandWaterStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"source":                    { "type": "string", "default": "region_masks" },
	# For "region_masks": which region ids count as water. If empty,
	# falls back to a single legacy outer_mask in ctx.
	"water_regions":             { "type": "array",  "default": [] },
	# For "region_masks" and "elevation" — the sea_level baseline so
	# downstream classification (trench/deep/shallow) has a reference.
	"sea_level_fallback":        { "type": "float",  "default": 0.42 },
	# For "percentile".
	"land_ratio_by_temperature": { "type": "array",  "default": [0.55, 0.50, 0.40] },
	"land_ratio":                { "type": "float",  "default": -1.0 },
}

func apply(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var source: String = String(_param(ctx, "source")).to_lower()
	match source:
		"region_masks":
			_apply_region_masks(hexmap, ctx)
		"elevation":
			_apply_elevation(hexmap, ctx)
		_:
			_apply_percentile(hexmap, ctx)

# Default mode: cells in any of the listed water regions are water,
# everything else is land. Authoritative coastline from the partition.
func _apply_region_masks(hexmap: HexMap, ctx: Dictionary) -> void:
	var water_regions: Array     = _param(ctx, "water_regions") as Array
	var region_masks: Dictionary = ctx.get("region_masks", {})
	# Aggregate the union of all water-region masks into a single set.
	var water: Dictionary = {}
	if water_regions.is_empty():
		# Legacy fallback: a single outer_mask if present.
		var legacy: Dictionary = ctx.get("outer_mask", {})
		for coord_v: Variant in legacy:
			water[coord_v] = true
	else:
		for region_id_v: Variant in water_regions:
			var region_id: String = String(region_id_v)
			var m: Dictionary = region_masks.get(region_id, {})
			for coord_v: Variant in m:
				water[coord_v] = true
	hexmap.sea_level = float(_param(ctx, "sea_level_fallback"))
	for coord: Vector2i in hexmap.coords:
		hexmap.land[coord] = not water.has(coord)
		hexmap.island_of[coord] = -1

# Elevation-vs-fallback mode: cells under sea_level are water. Picks
# up FloodPockets that pulled elevation below the threshold without
# the blueprint having to rewrite masks.
func _apply_elevation(hexmap: HexMap, ctx: Dictionary) -> void:
	var sea_level: float = float(_param(ctx, "sea_level_fallback"))
	hexmap.sea_level = sea_level
	for coord: Vector2i in hexmap.coords:
		var elev: float = float(hexmap.elevation.get(coord, 0.0))
		hexmap.land[coord] = elev >= sea_level
		hexmap.island_of[coord] = -1

# Percentile mode (legacy). For blueprints that rely entirely on noise
# + thresholds — no shape function upstream.
func _apply_percentile(hexmap: HexMap, ctx: Dictionary) -> void:
	var land_ratio: float = _resolve_land_ratio(ctx)
	var sea_level: float = _percentile(hexmap.elevation.values(), 1.0 - land_ratio)
	hexmap.sea_level = sea_level
	for coord: Vector2i in hexmap.coords:
		var elev: float = float(hexmap.elevation.get(coord, 0.0))
		hexmap.land[coord] = elev >= sea_level
		hexmap.island_of[coord] = -1

func _resolve_land_ratio(ctx: Dictionary) -> float:
	var fixed: float = float(_param(ctx, "land_ratio"))
	if fixed > 0.0:
		return fixed
	var by_temp: Array = _param(ctx, "land_ratio_by_temperature") as Array
	if by_temp.size() == 3:
		var t: int = int(ctx["laser"].temperature) if ctx.has("laser") else 1
		return float(by_temp[clampi(t, 0, 2)])
	return 0.5

static func _percentile(values: Array, p: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array = values.duplicate()
	sorted.sort()
	var idx: int = clampi(int(round(float(sorted.size() - 1) * clampf(p, 0.0, 1.0))), 0, sorted.size() - 1)
	return float(sorted[idx])
