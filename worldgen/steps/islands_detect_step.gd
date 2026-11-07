# IslandsDetectStep — finds the landmasses and sinks the small ones. Must run
# after LandWaterStep.
class_name IslandsDetectStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"min_island_size": { "type": "int", "default": 3 },
}

func apply(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	hexmap.detect_islands(int(_param(ctx, "min_island_size")))
