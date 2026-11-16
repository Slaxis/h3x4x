# ArenaErosionStep — the erosion of an arena, "pra dar o realismo" (J155): drops of
# rain fall on the land and run down, each taking soil where it runs fast and
# leaving it where it slows, so the valleys deepen between the blocks; then the
# slopes too steep to hold slide a little, a few times over. It works on the relief
# of the ArenaField that ArenaGridStep made.
class_name ArenaErosionStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"erosion":      { "type": "float", "default": 1.0 },   # drops of rain per hex of the map
	"slope_passes": { "type": "int",   "default": 3 },
	"talus":        { "type": "float", "default": 0.32 },  # the steepest a slope holds, in levels
	"slide":        { "type": "float", "default": 0.15 },  # the share of the excess that slides each pass
}
const DROP_STEPS: int = 48
const SCALE: float = 0.25   # the drops run on a quarter of the levels, as the scratch did

func apply(_hexmap: HexMap, ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var field: ArenaField = ctx.get("field")
	if field == null:
		push_error("ArenaErosionStep: no ArenaField; ArenaGridStep comes first")
		return
	var drops: int = int(float(field.n) * float(_param(ctx, "erosion")))
	_erode(field, rng, drops)
	_slopes(field, int(_param(ctx, "slope_passes")), float(_param(ctx, "talus")), float(_param(ctx, "slide")))

func _erode(field: ArenaField, rng: RandomNumberGenerator, drops: int) -> void:
	var e: PackedFloat32Array = field.level
	for i: int in field.n:
		e[i] *= SCALE
	for _d: int in drops:
		var h: int = rng.randi_range(0, field.n - 1)
		if e[h] <= 0.0:
			continue
		var sed: float = 0.0
		var water: float = 1.0
		for _step: int in DROP_STEPS:
			var low: int = -1
			var low_e: float = e[h]
			for nb: int in field.nbrs[h]:
				if e[nb] < low_e:
					low_e = e[nb]
					low = nb
			if low < 0:
				e[h] += sed
				break
			var slope: float = e[h] - low_e
			var cap: float = slope * water * 4.0
			if sed > cap:
				var dropped: float = (sed - cap) * 0.3
				e[h] += dropped
				sed -= dropped
			else:
				var take: float = minf((cap - sed) * 0.3, slope * 0.5)
				e[h] -= take
				sed += take
			h = low
			water *= 0.97
			if e[h] < 0.0:
				e[h] += sed * 0.5
				break
	for i: int in field.n:
		e[i] /= SCALE
	field.level = e

func _slopes(field: ArenaField, passes: int, talus: float, slide: float) -> void:
	var e: PackedFloat32Array = field.level
	for _p: int in passes:
		var delta := PackedFloat32Array()
		delta.resize(field.n)
		for h: int in field.n:
			for nb: int in field.nbrs[h]:
				var diff: float = e[h] - e[nb]
				if diff > talus:
					var move: float = (diff - talus) * slide
					delta[h] -= move
					delta[nb] += move
		for h: int in field.n:
			e[h] += delta[h]
	field.level = e
