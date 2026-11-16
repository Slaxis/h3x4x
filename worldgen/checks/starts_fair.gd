# StartsFair — the two sides of an arena lie about as far from its lanes (J155):
# for each side, the walk from its land to the hearts of the three lanes, summed and
# averaged over the land that reaches all three; the two averages differ by at most
# `max_gap` of their mean. The game then seats the second gang where its walk
# matches the first's.
class_name StartsFair
extends WorldgenCheck

const PARAMS: Dictionary = {
	"max_gap": { "type": "float", "default": 0.1 },
	"swim":    { "type": "bool",  "default": true },
}

func passes(hexmap: HexMap, ctx: Dictionary) -> bool:
	return gap(ArenaField.of(hexmap, ctx), bool(_param(ctx, "swim"))) <= float(_param(ctx, "max_gap"))

func failure_message(hexmap: HexMap, ctx: Dictionary) -> String:
	return "StartsFair: the sides' walks to the lanes differ by %.3f, over %.3f" % [gap(ArenaField.of(hexmap, ctx), bool(_param(ctx, "swim"))), float(_param(ctx, "max_gap"))]

# How much farther one side lies from the lanes than the other, as a share of the
# mean; 1 when a side has no land that reaches every lane.
static func gap(field: ArenaField, swim: bool) -> float:
	var maps: Array[PackedInt32Array] = []
	for heart: int in field.hearts:
		if heart < 0:
			return 1.0
		maps.append(field.walk_distances(PackedInt32Array([heart]), swim))
	if maps.is_empty():
		return 1.0
	var means: Array[float] = []
	for which: int in [1, 2]:
		var total: float = 0.0
		var count: int = 0
		for i: int in field.side_land(which):
			var sum: int = 0
			var ok: bool = true
			for d: PackedInt32Array in maps:
				if d[i] >= ArenaField.FAR:
					ok = false
					break
				sum += d[i]
			if ok:
				total += float(sum)
				count += 1
		if count == 0:
			return 1.0
		means.append(total / float(count))
	return absf(means[0] - means[1]) / maxf((means[0] + means[1]) * 0.5, 1.0)
