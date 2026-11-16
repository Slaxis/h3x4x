# SidesFair — the two sides of an arena hold about as much open land (J155): the
# difference, over the land of both, is at most `max_unfair`.
class_name SidesFair
extends WorldgenCheck

const PARAMS: Dictionary = {
	"max_unfair": { "type": "float", "default": 0.15 },
}

func passes(hexmap: HexMap, ctx: Dictionary) -> bool:
	return unfair(ArenaField.of(hexmap, ctx)) <= float(_param(ctx, "max_unfair"))

func failure_message(hexmap: HexMap, ctx: Dictionary) -> String:
	return "SidesFair: the sides differ by %.3f of their land, over %.3f" % [unfair(ArenaField.of(hexmap, ctx)), float(_param(ctx, "max_unfair"))]

static func unfair(field: ArenaField) -> float:
	var a: int = field.side_land(1).size()
	var b: int = field.side_land(2).size()
	return absf(float(a - b)) / maxf(float(a + b), 1.0)
