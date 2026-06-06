# CoastBoundarySmoothness — invariant: the water cells touching the
# coast aren't "jagged" pixels with no water company. For every water
# cell that has at least one LAND neighbour (i.e. sits on the
# coastline), count how many of its 6 hex neighbours are water. A
# pixelated single-cell intrusion gets 0 or 1 water neighbours; a
# smooth coast gets ≥2.
#
# Fails when more than `max_jagged_pct` percent of coastline-water-cells
# are jagged. Catches: LineCutPartition noise too aggressive, leaving
# isolated outer pixels poking into the inner region.
class_name CoastBoundarySmoothness
extends WorldgenCheck

const PARAMS: Dictionary = {
	"max_jagged_pct":  { "type": "float", "default": 10.0 },
	# A boundary cell with FEWER water neighbours than this counts as
	# jagged. Default 2 — a smooth coast tile sees water on both sides
	# along the shore.
	"min_water_nb":    { "type": "int",   "default": 2 },
}

func passes(hexmap: HexMap, ctx: Dictionary) -> bool:
	var stats: Dictionary = _scan(hexmap, int(_param(ctx, "min_water_nb")))
	if stats["boundary_total"] == 0:
		return false    # no coast at all — definitely not OK
	return stats["jagged_pct"] <= float(_param(ctx, "max_jagged_pct"))

func failure_message(hexmap: HexMap, ctx: Dictionary) -> String:
	var stats: Dictionary = _scan(hexmap, int(_param(ctx, "min_water_nb")))
	if stats["boundary_total"] == 0:
		return "CoastBoundarySmoothness: no coastline water cells detected"
	return ("CoastBoundarySmoothness: expected ≤%.1f%% jagged coast cells, got %.1f%% (%d / %d)"
		% [float(_param(ctx, "max_jagged_pct")), stats["jagged_pct"],
		   stats["jagged"], stats["boundary_total"]])

# Returns { boundary_total, jagged, jagged_pct }. boundary_total counts
# every water cell that has at least one land neighbour.
static func _scan(hexmap: HexMap, min_water_nb: int) -> Dictionary:
	var total: int = 0
	var jagged: int = 0
	for coord: Vector2i in hexmap.coords:
		if hexmap.land.get(coord, false):
			continue
		var water_nb: int = 0
		var land_nb:  int = 0
		for nb: Vector2i in Hex.neighbors(coord):
			if not hexmap.land.has(nb):
				continue    # off-map — neither water nor land
			if hexmap.land[nb]:
				land_nb += 1
			else:
				water_nb += 1
		if land_nb == 0:
			continue    # not a coast water cell
		total += 1
		if water_nb < min_water_nb:
			jagged += 1
	var pct: float = 0.0 if total == 0 else 100.0 * float(jagged) / float(total)
	return { "boundary_total": total, "jagged": jagged, "jagged_pct": pct }
