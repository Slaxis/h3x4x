# IslandsDetectStep — wraps the engine's island flood-fill detector.
# Populates `hexmap.islands` (Array of coord arrays) and
# `hexmap.island_of[coord]` (id per coord). Must run AFTER LandWaterStep.
class_name IslandsDetectStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"min_island_size": { "type": "int", "default": 3 },
}

func apply(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var min_size: int = int(_param(ctx, "min_island_size"))
	HexMapGen._detect_islands(hexmap, min_size)
