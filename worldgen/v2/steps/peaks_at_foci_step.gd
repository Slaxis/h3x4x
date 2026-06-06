# PeaksAtFociStep — places exactly 2 peaks at the foci of a randomised
# ellipse. The ellipse is anchored on the CENTROID of the active
# region's cells (so foci end up inside playable land even when the
# region is irregular). Semi-major axis is clamped so both foci stay
# in-region — walks ± along the rotation axis from the centroid until
# it crosses out, picks the min of the two distances times a safety
# factor.
#
# Each focus gets the corresponding `peaks[i]` entry's elevation + tag.
# Distance between foci is c = a × eccentricity; pick the eccentricity
# range to control how close / far the pair lands.
#
# Region-scoped: foci, anchors and bumps are restricted to the active
# region. No `anchor_on_inner_region` / `region` flags — that's the
# pipeline's job, not the step's.
#
# Outputs in ctx:
#   • peaks_by_tag: Dictionary[String, Array[Vector2i]] — coord lists
#                    indexed by tag; appends to any existing entries.
class_name PeaksAtFociStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"semi_major_pct_range":  { "type": "array", "default": [12, 22] },
	"eccentricity_range":    { "type": "array", "default": [0.4, 0.75] },
	"rotation_random":       { "type": "bool",  "default": true },
	"peaks":                 { "type": "array", "default": [] },
	"bump_radius_pct":       { "type": "float", "default": 6.0 },
	# Walk-clamp safety factor: 0.85 keeps foci 15% short of the
	# region's boundary along the rotation axis, so the gaussian bump
	# doesn't bleed across.
	"inner_clamp_safety":    { "type": "float", "default": 0.85 },
	# When set (size 2: [min, max]) AND an upstream ellipse was stashed
	# in ctx, OVERRIDES the focal distance: c = randf_range(min, max) ×
	# semi_major. Use this to decouple peak distance from the ellipse's
	# shape — an elongated disc can still have closely-spaced peaks.
	# E.g. [0.20, 0.40] = picos a 20-40% do semi_major do centro.
	"focal_pct_range":       { "type": "array", "default": [] },
}

func apply(hexmap: HexMap, ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var peaks_cfg: Array = _param(ctx, "peaks") as Array
	if peaks_cfg.size() != 1 and peaks_cfg.size() != 2:
		return
	# Single-peak mode: drop one peak at the ellipse centre and stop.
	# Used by sub-regions like "babilonia" that need ONE morro instead
	# of the two-focus arrangement.
	if peaks_cfg.size() == 1:
		var centre_1: Vector2 = _region_centroid(hexmap, ctx)
		if ctx.has("ellipse_center"):
			centre_1 = ctx["ellipse_center"]
		var bump_r: float = float(hexmap.width) * float(_param(ctx, "bump_radius_pct")) / 100.0
		var peaks_by_tag_1: Dictionary = ctx.get("peaks_by_tag", {})
		Log.log(PeaksAtFociStep, "info",
			"        single peak at (%.1f, %.1f)" % [centre_1.x, centre_1.y])
		_apply_peak(hexmap, ctx, centre_1, peaks_cfg[0], bump_r, peaks_by_tag_1)
		ctx["peaks_by_tag"] = peaks_by_tag_1
		return
	var w: float = float(hexmap.width)
	var centre: Vector2
	var semi_major: float
	var ecc: float
	var rot_rad: float
	# Prefer an ellipse already drawn this attempt (EllipticalDiskStep
	# stashes its params) — picos cravados nos focos do mesmo disco.
	# Falls back to sampling a fresh ellipse from PARAMS if no disc
	# upstream.
	if ctx.has("ellipse_center"):
		centre     = ctx["ellipse_center"]
		semi_major = float(ctx.get("ellipse_semi_major", 0.0))
		ecc        = float(ctx.get("ellipse_eccentricity", 0.0))
		rot_rad    = float(ctx.get("ellipse_rotation_rad", 0.0))
		# focal_pct_range override: pick a new c independent of the disc's
		# eccentricity so peaks can sit closer to the centre than the
		# disc's geometric foci.
		var focal_range: Array = _param(ctx, "focal_pct_range") as Array
		if focal_range.size() == 2:
			var f_pct: float = rng.randf_range(float(focal_range[0]), float(focal_range[1]))
			ecc = clampf(f_pct, 0.0, 0.95)
	else:
		centre = _region_centroid(hexmap, ctx)
		var sm_range: Array   = _param(ctx, "semi_major_pct_range") as Array
		var ecc_range: Array  = _param(ctx, "eccentricity_range") as Array
		var sm_pct: float = rng.randf_range(float(sm_range[0]), float(sm_range[1]))
		ecc = rng.randf_range(float(ecc_range[0]), float(ecc_range[1]))
		semi_major = w * sm_pct / 100.0
		var rotation_deg: float = 0.0
		if bool(_param(ctx, "rotation_random")):
			rotation_deg = rng.randf_range(0.0, 360.0)
		rot_rad = deg_to_rad(rotation_deg)
		# Clamp semi_major × ecc so both foci stay in-region along the
		# rotation axis. Walks ± from centre and takes the minimum reach.
		var max_c: float = _max_focal_in_region(hexmap, ctx, centre, rot_rad)
		if max_c > 0.0 and semi_major * ecc > max_c:
			semi_major = max_c / maxf(ecc, 0.001)
	var c_focal: float = semi_major * ecc
	var dx: float = c_focal * cos(rot_rad)
	var dy: float = c_focal * sin(rot_rad)
	var f1 := Vector2(centre.x + dx, centre.y + dy)
	var f2 := Vector2(centre.x - dx, centre.y - dy)
	# Assign peaks[0] to whichever focus is "higher" on the map (smaller
	# y) so the order is stable across seeds.
	var primary: Vector2 = f1 if f1.y < f2.y else f2
	var secondary: Vector2 = f2 if primary == f1 else f1
	var bump_radius: float = w * float(_param(ctx, "bump_radius_pct")) / 100.0
	Log.log(PeaksAtFociStep, "info",
		("        foci: c=%.1f at (%.1f,%.1f) and (%.1f,%.1f) (centre=(%.1f,%.1f) rot=%.0f° ecc=%.2f)"
			% [c_focal, primary.x, primary.y, secondary.x, secondary.y,
			   centre.x, centre.y, rad_to_deg(rot_rad), ecc]))
	var peaks_by_tag: Dictionary = ctx.get("peaks_by_tag", {})
	_apply_peak(hexmap, ctx, primary,   peaks_cfg[0], bump_radius, peaks_by_tag)
	_apply_peak(hexmap, ctx, secondary, peaks_cfg[1], bump_radius, peaks_by_tag)
	ctx["peaks_by_tag"] = peaks_by_tag

func _apply_peak(hexmap: HexMap, ctx: Dictionary, pos: Vector2,
                 peak_cfg: Variant, bump_radius: float,
                 peaks_by_tag: Dictionary) -> void:
	var peak: Dictionary = peak_cfg if peak_cfg is Dictionary else {}
	var target_elev: float = float(peak.get("elevation", 0.90))
	var tag: String = String(peak.get("tag", ""))
	var anchor: Vector2i = Vector2i(int(round(pos.x)), int(round(pos.y)))
	# Clamp to nearest valid coord if the focal sits just off the rect.
	if not hexmap.coords.has(anchor):
		anchor.x = clampi(anchor.x, 0, hexmap.width - 1)
		anchor.y = clampi(anchor.y, 0, hexmap.height - 1)
	# When an ellipse is stashed in ctx, CONFINE the bump to cells inside
	# it. This lets bump_radius be generous without leaking past the
	# region's edge — the ellipse already respects EllipticalDiskStep's
	# margin_pct. Pre-compute the rotation transform once.
	var has_ellipse: bool      = ctx.has("ellipse_center")
	var e_center: Vector2      = ctx.get("ellipse_center", Vector2.ZERO)
	var e_a: float             = float(ctx.get("ellipse_semi_major", 0.0))
	var e_b: float             = float(ctx.get("ellipse_semi_minor", 0.0))
	var e_rot: float           = float(ctx.get("ellipse_rotation_rad", 0.0))
	var e_cos: float           = cos(e_rot)
	var e_sin: float           = sin(e_rot)
	var e_a2: float            = e_a * e_a
	var e_b2: float            = e_b * e_b
	var two_r2: float = 2.0 * bump_radius * bump_radius
	var r2_max: float = (bump_radius * 2.0) * (bump_radius * 2.0)
	for coord_v: Variant in _scope_cells(hexmap, ctx):
		var coord: Vector2i = coord_v
		# Ellipse-confinement check — keeps the bump from leaking out of
		# the disc into cells near the map border or coastline.
		if has_ellipse and e_a > 0.0 and e_b > 0.0:
			var px: float = float(coord.x) - e_center.x
			var py: float = float(coord.y) - e_center.y
			var xr: float =  px * e_cos + py * e_sin
			var yr: float = -px * e_sin + py * e_cos
			if (xr * xr) / e_a2 + (yr * yr) / e_b2 > 1.0:
				continue
		var dx: float = float(coord.x - anchor.x)
		var dy: float = float(coord.y - anchor.y)
		var dist2: float = dx * dx + dy * dy
		if dist2 > r2_max:
			continue
		var falloff: float = exp(-dist2 / two_r2)
		var current: float = float(hexmap.elevation.get(coord, 0.0))
		var bumped: float = lerp(current, target_elev, falloff)
		if bumped > current:
			hexmap.elevation[coord] = bumped
	if tag != "":
		var bucket: Array = peaks_by_tag.get(tag, [])
		bucket.append(anchor)
		peaks_by_tag[tag] = bucket

# Centroid of the active region's cells. Falls back to map centre if
# no region is bound.
func _region_centroid(hexmap: HexMap, ctx: Dictionary) -> Vector2:
	var region_cells: Dictionary = ctx.get("region_cells", {})
	if region_cells.is_empty():
		return Vector2(float(hexmap.width) * 0.5, float(hexmap.height) * 0.5)
	var sum_x: float = 0.0
	var sum_y: float = 0.0
	var count: int = 0
	for coord_v: Variant in region_cells:
		var coord: Vector2i = coord_v
		sum_x += float(coord.x)
		sum_y += float(coord.y)
		count += 1
	if count == 0:
		return Vector2(float(hexmap.width) * 0.5, float(hexmap.height) * 0.5)
	return Vector2(sum_x / count, sum_y / count)

# Walks ± along the rotation axis from `centre` until it leaves the
# active region or the map. Returns the min of the two distances times
# the safety factor — that's the max focal distance both foci can take
# without crossing out.
func _max_focal_in_region(hexmap: HexMap, ctx: Dictionary,
                           centre: Vector2, rot_rad: float) -> float:
	var region_cells: Dictionary = ctx.get("region_cells", {})
	if region_cells.is_empty():
		return 0.0
	var dir_x: float = cos(rot_rad)
	var dir_y: float = sin(rot_rad)
	var safety: float = clampf(float(_param(ctx, "inner_clamp_safety")), 0.1, 1.0)
	var fwd: float = _walk_until_out(hexmap, region_cells, centre,  dir_x,  dir_y)
	var bwd: float = _walk_until_out(hexmap, region_cells, centre, -dir_x, -dir_y)
	return minf(fwd, bwd) * safety

static func _walk_until_out(hexmap: HexMap, region_cells: Dictionary,
                             start: Vector2, dx: float, dy: float) -> float:
	# Region membership is authoritative — axial hex coords can have
	# negative y for valid cells (offset coordinates), so we don't
	# pre-clip on map bounds. See EllipticalDiskStep._walk_until_out.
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
