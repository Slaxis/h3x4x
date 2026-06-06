# PolarFreezeStep — flips every water cell below `ice_temp_max` to
# `frozen_water`. Trenches stay liquid (convection from the abyss
# prevents a coherent ice crust). Must run AFTER PaintTerrain so the
# water-family ids are already in place.
class_name PolarFreezeStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"ice_temp_max":          { "type": "float",  "default": 5.0 },
	"skip_terrains":         { "type": "array",  "default": ["trench"] },
	"frozen_terrain_id":     { "type": "string", "default": "frozen_water" },
}

func apply(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var max_t: float = float(_param(ctx, "ice_temp_max"))
	var skip: Array = _param(ctx, "skip_terrains") as Array
	var frozen_id: String = String(_param(ctx, "frozen_terrain_id"))
	var skip_set: Dictionary = {}
	for s_v: Variant in skip:
		skip_set[String(s_v)] = true
	for coord: Vector2i in hexmap.coords:
		if hexmap.land.get(coord, false):
			continue
		var terrain: String = String(hexmap.terrain.get(coord, ""))
		if skip_set.has(terrain):
			continue
		var temp: float = float(hexmap.temperature.get(coord, 50.0))
		if temp < max_t:
			hexmap.terrain[coord] = frozen_id
