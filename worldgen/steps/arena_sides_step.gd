# ArenaSidesStep — the two sides of an arena and its lanes (J155). The split cuts
# the grid in two, "abaixo da diagonal regiao inicial do player A e acima da
# diagonal a regiao do player B", bent by the warp with the grid; a band along the
# cut belongs to neither, "excluir uma banda da diagonal com a distancia minima",
# so whoever starts on one side starts at least `min_dist` hexes from the other.
# The blocks on the axis of the split are the lanes, and each has its heart, the
# open land nearest the middle of its block.
#
# It writes the regions of the map: `side_a` and `side_b`, the open land of each
# side; `lane_0`, `lane_1` and `lane_2`, each lane's open land; and `rim`, the
# ring of the border. The hearts of the lanes go in `hearts`, by the lane's id.
class_name ArenaSidesStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"split":    { "type": "string", "default": "diagonal" },
	"min_dist": { "type": "int",    "default": 16 },
}

func apply(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var field: ArenaField = ctx.get("field")
	if field == null:
		push_error("ArenaSidesStep: no ArenaField; ArenaGridStep comes first")
		return
	var split: String = String(_param(ctx, "split"))
	var raw := PackedInt32Array()
	raw.resize(field.n)
	for i: int in field.n:
		raw[i] = ArenaGridStep.raw_side(split, field.g[i])
	var edge := PackedByteArray()
	edge.resize(field.n)
	for i: int in field.n:
		for nb: int in field.nbrs[i]:
			if raw[nb] != raw[i]:
				edge[i] = 1
				break
	var cut: PackedInt32Array = field.hex_distances(func(i: int) -> bool: return edge[i] == 1)
	var half: float = float(_param(ctx, "min_dist")) * 0.5
	var side: PackedInt32Array = field.side
	for i: int in field.n:
		side[i] = 0 if float(cut[i]) < half or (field.rim_blocks and field.rim[i] == 1) else raw[i]
	field.side = side
	hexmap.regions["side_a"] = _cells(field, field.side_land(1))
	hexmap.regions["side_b"] = _cells(field, field.side_land(2))
	var rim: Array[Vector2i] = []
	for i: int in field.n:
		if field.rim[i] == 1:
			rim.append(field.coords[i])
	hexmap.regions["rim"] = rim
	var hearts := PackedInt32Array()
	for k: int in field.lanes.size():
		var b: int = field.lanes[k]
		var land: PackedInt32Array = field.lane_land(k)
		hexmap.regions["lane_%d" % k] = _cells(field, land)
		var middle := Vector2(float(b % 3) + 0.5, float(b / 3) + 0.5)
		var best: int = -1
		var best_d: float = INF
		for i: int in land:
			var d: float = field.g[i].distance_squared_to(middle)
			if d < best_d:
				best_d = d
				best = i
		hearts.append(best)
		if best >= 0:
			hexmap.hearts["lane_%d" % k] = field.coords[best]
	field.hearts = hearts

static func _cells(field: ArenaField, list: PackedInt32Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in list:
		out.append(field.coords[i])
	return out
