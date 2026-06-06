# WaterPctInRange — invariant: water cells percentage falls within
# [min_pct, max_pct]. Solid_air cells are excluded from both numerator
# and denominator (sky doesn't count as water OR land).
class_name WaterPctInRange
extends WorldgenCheck

const PARAMS: Dictionary = {
	"min_pct": { "type": "float", "default": 0.0 },
	"max_pct": { "type": "float", "default": 100.0 },
}

func passes(hexmap: HexMap, ctx: Dictionary) -> bool:
	var pct: float = _water_pct(hexmap)
	return pct >= float(_param(ctx, "min_pct")) and pct <= float(_param(ctx, "max_pct"))

func failure_message(hexmap: HexMap, ctx: Dictionary) -> String:
	return ("WaterPctInRange: expected water%% in [%.1f, %.1f], got %.1f"
		% [float(_param(ctx, "min_pct")), float(_param(ctx, "max_pct")), _water_pct(hexmap)])

static func _water_pct(hexmap: HexMap) -> float:
	var total: int = 0
	var water: int = 0
	for coord: Vector2i in hexmap.coords:
		var terrain: String = String(hexmap.terrain.get(coord, ""))
		if terrain == "solid_air":
			continue
		total += 1
		if not hexmap.land.get(coord, false):
			water += 1
	return 100.0 * float(water) / float(maxi(total, 1))
