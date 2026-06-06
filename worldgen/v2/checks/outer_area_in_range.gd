# OuterAreaInRange — invariant: a named LineCutPartition's actual
# outer area (as a fraction of its source — the whole map for a
# top-level cut, or a parent region for a sub-cut) falls within
# [min_ratio, max_ratio]. Param `region` selects which partition's
# bookkeeping to read.
#
# Reads `line_cut_<region>_outer_ratio_actual` stashed by
# LineCutPartition. N/A for blueprints whose `region` doesn't come
# from a LineCutPartition.
class_name OuterAreaInRange
extends WorldgenCheck

const PARAMS: Dictionary = {
	"region":    { "type": "string", "default": "" },
	"min_ratio": { "type": "float",  "default": 0.0 },
	"max_ratio": { "type": "float",  "default": 1.0 },
}

func passes(_hexmap: HexMap, ctx: Dictionary) -> bool:
	var actual: float = _read_actual(ctx)
	if actual < 0.0:
		return false    # LineCutPartition for the named region didn't run
	return actual >= float(_param(ctx, "min_ratio")) and actual <= float(_param(ctx, "max_ratio"))

func failure_message(_hexmap: HexMap, ctx: Dictionary) -> String:
	var actual: float = _read_actual(ctx)
	var region: String = String(_param(ctx, "region"))
	if actual < 0.0:
		return "OuterAreaInRange: no line_cut data for region '%s' (declare a LineCutPartition for it)" % region
	return ("OuterAreaInRange[%s]: expected outer_ratio in [%.3f, %.3f], got %.3f"
		% [region, float(_param(ctx, "min_ratio")), float(_param(ctx, "max_ratio")), actual])

func _read_actual(ctx: Dictionary) -> float:
	var region: String = String(_param(ctx, "region"))
	var key: String = "line_cut_" + (region if region != "" else "default") + "_outer_ratio_actual"
	return float(ctx.get(key, -1.0))
