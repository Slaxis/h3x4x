# LanesReached — every lane of an arena holds some open land, and both sides reach
# it, walking or through the shallow with `swim` (J155): the lanes are where the
# two sides meet.
class_name LanesReached
extends WorldgenCheck

const PARAMS: Dictionary = {
	"lane_land": { "type": "int",  "default": 6 },
	"swim":      { "type": "bool", "default": true },
}

func passes(hexmap: HexMap, ctx: Dictionary) -> bool:
	return _missing(hexmap, ctx) < 0

func failure_message(hexmap: HexMap, ctx: Dictionary) -> String:
	return "LanesReached: lane %d has under %d hexes of land, or a side does not reach it" % [_missing(hexmap, ctx), int(_param(ctx, "lane_land"))]

# The first lane that fails, -1 when none does.
func _missing(hexmap: HexMap, ctx: Dictionary) -> int:
	var field: ArenaField = ArenaField.of(hexmap, ctx)
	var swim: bool = bool(_param(ctx, "swim"))
	var from_a: PackedInt32Array = field.walk_distances(field.side_land(1), swim)
	var from_b: PackedInt32Array = field.walk_distances(field.side_land(2), swim)
	for k: int in field.lanes.size():
		var land: PackedInt32Array = field.lane_land(k)
		if land.size() < int(_param(ctx, "lane_land")):
			return k
		var by_a: bool = false
		var by_b: bool = false
		for i: int in land:
			by_a = by_a or from_a[i] < ArenaField.FAR
			by_b = by_b or from_b[i] < ArenaField.FAR
		if not (by_a and by_b):
			return k
	return -1
