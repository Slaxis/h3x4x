# RegionLandInRange — invariant: the land of a region of the template falls
# within [min_pct, max_pct] percent of its cells. With no `region`, every region
# of the template must hold. A region the template does not have fails (J154).
class_name RegionLandInRange
extends WorldgenCheck

const PARAMS: Dictionary = {
	"region":  { "type": "string", "default": "" },
	"min_pct": { "type": "float",  "default": 0.0 },
	"max_pct": { "type": "float",  "default": 100.0 },
}

func passes(hexmap: HexMap, ctx: Dictionary) -> bool:
	return _offender(hexmap, ctx) == ""

func failure_message(hexmap: HexMap, ctx: Dictionary) -> String:
	var id: String = _offender(hexmap, ctx)
	if not hexmap.regions.has(id):
		return "RegionLandInRange: the template has no region '%s'" % id
	return ("RegionLandInRange: expected land%% of region '%s' in [%.1f, %.1f], got %.1f"
		% [id, float(_param(ctx, "min_pct")), float(_param(ctx, "max_pct")), land_pct(hexmap, id)])

# The share of land among the cells of a region, 0 to 100; 0 when it has none.
static func land_pct(hexmap: HexMap, region: String) -> float:
	var cells: Array = hexmap.regions.get(region, [])
	if cells.is_empty():
		return 0.0
	var land: int = 0
	for c: Vector2i in cells:
		if hexmap.is_land(c):
			land += 1
	return 100.0 * float(land) / float(cells.size())

# The first region out of range, "" when every one holds.
func _offender(hexmap: HexMap, ctx: Dictionary) -> String:
	var wanted: String = String(_param(ctx, "region"))
	var ids: Array = [wanted] if wanted != "" else hexmap.regions.keys()
	var low: float = float(_param(ctx, "min_pct"))
	var high: float = float(_param(ctx, "max_pct"))
	for id_v: Variant in ids:
		var id: String = String(id_v)
		if not hexmap.regions.has(id):
			return id
		var pct: float = land_pct(hexmap, id)
		if pct < low or pct > high:
			return id
	return ""
