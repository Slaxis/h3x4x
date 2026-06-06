# LandIsSingleComponent — invariant: the land cells form essentially
# ONE connected component (one big island + at most `max_extra_islands`
# tiny strays). Catches blueprints whose noise / depressions fragmented
# the continent into a scattered archipelago when a single landmass
# was intended.
#
# Requires `IslandsDetectStep` to have run upstream (populates
# `hexmap.islands`). If no islands list exists, the check is N/A.
#
# Threshold: the biggest island must hold at least `min_majority_pct`
# of the total land cells. The rest can be a few stragglers up to
# `max_extra_islands` before this fails.
class_name LandIsSingleComponent
extends WorldgenCheck

const PARAMS: Dictionary = {
	"max_extra_islands":  { "type": "int",   "default": 0 },
	"min_majority_pct":   { "type": "float", "default": 95.0 },
}

func passes(hexmap: HexMap, ctx: Dictionary) -> bool:
	var info: Dictionary = _summarise(hexmap)
	if info.is_empty():
		return false
	return (info["extras"] <= int(_param(ctx, "max_extra_islands"))
		and info["majority_pct"] >= float(_param(ctx, "min_majority_pct")))

func failure_message(hexmap: HexMap, ctx: Dictionary) -> String:
	var info: Dictionary = _summarise(hexmap)
	if info.is_empty():
		return "LandIsSingleComponent: no islands detected (IslandsDetectStep missing?)"
	return ("LandIsSingleComponent: expected 1 main island ≥%.1f%% of land + ≤%d extras, got %d islands, biggest = %.1f%%"
		% [float(_param(ctx, "min_majority_pct")), int(_param(ctx, "max_extra_islands")),
		   info["count"], info["majority_pct"]])

# Returns { count, extras, majority_pct } describing the current
# islands state. Empty dict if no islands were detected at all.
static func _summarise(hexmap: HexMap) -> Dictionary:
	var islands: Array = hexmap.islands
	if islands.is_empty():
		return {}
	var biggest: int = 0
	var total: int = 0
	for island_v: Variant in islands:
		var island: Array = island_v
		total += island.size()
		if island.size() > biggest:
			biggest = island.size()
	var majority_pct: float = 0.0 if total == 0 else 100.0 * float(biggest) / float(total)
	return {
		"count":        islands.size(),
		"extras":       islands.size() - 1,
		"majority_pct": majority_pct,
	}
