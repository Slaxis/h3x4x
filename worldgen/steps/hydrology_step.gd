# HydrologyStep — wraps the engine's Hydrology.compute pass. Builds
# rivers + lakes + per-cell flow_accumulation from the elevation +
# humidity fields. Must run AFTER LandWaterStep + ClimateStep.
class_name HydrologyStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"stream_threshold": { "type": "float", "default": 12.0 },
	"river_threshold":  { "type": "float", "default": 40.0 },
}

func apply(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var stream: float = float(_param(ctx, "stream_threshold"))
	var river:  float = float(_param(ctx, "river_threshold"))
	Hydrology.compute(hexmap, stream, river)
