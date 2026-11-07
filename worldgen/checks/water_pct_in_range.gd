# WaterPctInRange — invariant: the share of water cells falls within
# [min_pct, max_pct].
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
	return 100.0 - float(hexmap.stats()["land_pct"])
