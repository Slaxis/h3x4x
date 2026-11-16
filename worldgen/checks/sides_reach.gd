# SidesReach — the two sides of an arena reach each other, walking, or through the
# shallow with `swim` (J155): a gang can always get to the other.
class_name SidesReach
extends WorldgenCheck

const PARAMS: Dictionary = {
	"swim": { "type": "bool", "default": true },
}

func passes(hexmap: HexMap, ctx: Dictionary) -> bool:
	var field: ArenaField = ArenaField.of(hexmap, ctx)
	var a: PackedInt32Array = field.side_land(1)
	var b: PackedInt32Array = field.side_land(2)
	if a.is_empty() or b.is_empty():
		return false
	var d: PackedInt32Array = field.walk_distances(a, bool(_param(ctx, "swim")))
	for i: int in b:
		if d[i] < ArenaField.FAR:
			return true
	return false

func failure_message(_hexmap: HexMap, _ctx: Dictionary) -> String:
	return "SidesReach: the two sides of the arena do not reach each other"
