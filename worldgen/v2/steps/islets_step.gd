# IsletsStep — scatters small elevation BUMPS across the active region.
# Each islet is a circular gaussian bump above the surrounding terrain.
# Region-scoped: only deposits within `ctx["region_cells"]`. Same step
# works in a coastal sea pipeline (bumps that pierce the water as
# islands) and in a mainland pipeline (small hills) — the SCOPE
# decides the meaning, not the step.
#
# Count scales with laser intensity via `count_by_intensity: [low, mid,
# high]`. Position separation uses hex distance with `min_separation`.
class_name IsletsStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"count_by_intensity": { "type": "array", "default": [3, 5, 8] },
	"radius_range":       { "type": "array", "default": [2, 5] },
	"target_elev_range":  { "type": "array", "default": [0.55, 0.65] },
	"min_separation":     { "type": "int",   "default": 4 },
	# When true, anchor cells must sit at least radius+1 cells from the
	# map border. Useful when the active region hugs an edge and bumps
	# would otherwise clip into the map's frame.
	"no_border_clip":     { "type": "bool",  "default": false },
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
	var no_border: bool     = bool(_param(ctx, "no_border_clip"))
	# Pool of valid anchor coords — region scope filters automatically.
	var pool: Array[Vector2i] = []
	for coord_v: Variant in _scope_cells(hexmap, ctx):
		var coord: Vector2i = coord_v
		if no_border and not _away_from_border(coord, hexmap, int(radius_range[1]) + 1):
			continue
		pool.append(coord)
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
		_apply_bump(hexmap, ctx, pick, radius, target_elev)

# Gaussian bump centred on `anchor`. Cells OUTSIDE the active region
# are skipped — bumps don't leak across region boundaries. Only writes
# when the bumped value is higher than current (idempotent).
func _apply_bump(hexmap: HexMap, ctx: Dictionary, anchor: Vector2i,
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
		var bumped: float = lerp(current, target_elev, falloff)
		if bumped > current:
			hexmap.elevation[coord] = bumped

static func _away_from_border(coord: Vector2i, hexmap: HexMap, margin: int) -> bool:
	if coord.x < margin or coord.x >= hexmap.width - margin:
		return false
	if coord.y < margin or coord.y >= hexmap.height - margin:
		return false
	return true
