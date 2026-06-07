# DeepPocketsStep — the dual of IsletsStep. Scatters N gaussian
# DEPRESSIONS across the active region, pulling local elevation DOWN
# toward the target. Cells that would end up higher than current are
# left alone (only writes when depressed < current) — the inverse of
# IsletsStep's `if bumped > current` rule.
#
# Use it to carve trenches / abyssal pockets / deep-water spots inside
# a region. When you also want islands in the same region, chain an
# IsletsStep after — order doesn't matter because each step only
# writes in its own direction.
#
# Region-scoped: only deposits within `ctx["region_cells"]`. The bump
# is gaussian centred on `anchor`; cells outside the region are
# never touched.
class_name DeepPocketsStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"count_by_intensity": { "type": "array", "default": [3, 5, 8] },
	"radius_range":       { "type": "array", "default": [2, 5] },
	# Target elevation at the pocket centre. Pick values below the
	# blueprint's sea_level so cells reading "shallow water" downstream
	# get pushed into "deep_water" / "trench" classification.
	"target_elev_range":  { "type": "array", "default": [0.10, 0.25] },
	"min_separation":     { "type": "int",   "default": 4 },
}

func apply(hexmap: HexMap, ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var by_intensity: Array = _param(ctx, "count_by_intensity") as Array
	if by_intensity.size() != 3:
		return
	var intensity: int = int(ctx["laser"].intensity) if ctx.has("laser") else 0
	var count: int = int(by_intensity[clampi(intensity, 0, 2)])
	if count <= 0:
		return
	var radius_range: Array = _param(ctx, "radius_range") as Array
	var elev_range: Array   = _param(ctx, "target_elev_range") as Array
	var min_sep: int        = int(_param(ctx, "min_separation"))
	# Pool of valid anchor coords — region scope filters automatically.
	var pool: Array[Vector2i] = []
	for coord_v: Variant in _scope_cells(hexmap, ctx):
		pool.append(coord_v)
	if pool.is_empty():
		return
	var placed: Array[Vector2i] = []
	var attempts: int = count * 8
	while placed.size() < count and attempts > 0:
		attempts -= 1
		var pick: Vector2i = pool[rng.randi() % pool.size()]
		var too_close: bool = false
		for prev: Vector2i in placed:
			if Hex.distance(pick, prev) < min_sep:
				too_close = true
				break
		if too_close:
			continue
		placed.append(pick)
		var radius: float = rng.randf_range(float(radius_range[0]), float(radius_range[1]))
		var target_elev: float = rng.randf_range(float(elev_range[0]), float(elev_range[1]))
		_apply_depression(hexmap, ctx, pick, radius, target_elev)

# Gaussian DEPRESSION centred on `anchor`. Only writes when the
# depressed value is LOWER than current (idempotent and doesn't
# accidentally erode terrain placed by later steps).
func _apply_depression(hexmap: HexMap, ctx: Dictionary, anchor: Vector2i,
                       radius: float, target_elev: float) -> void:
	var two_r2: float = 2.0 * radius * radius
	var r2_max: float = (radius * 2.0) * (radius * 2.0)
	for coord_v: Variant in _scope_cells(hexmap, ctx):
		var coord: Vector2i = coord_v
		var dx: float = float(coord.x - anchor.x)
		var dy: float = float(coord.y - anchor.y)
		var dist2: float = dx * dx + dy * dy
		if dist2 > r2_max:
			continue
		var falloff: float = exp(-dist2 / two_r2)
		var current: float = float(hexmap.elevation.get(coord, 0.0))
		var depressed: float = lerp(current, target_elev, falloff)
		if depressed < current:
			hexmap.elevation[coord] = depressed
