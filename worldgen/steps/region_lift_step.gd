# RegionLiftStep — calibrates the noise to the drawing of the template: it
# raises the relief inside each region of the template and moves the rest of
# the map by `outside`, so the land tends to where the template wants it while
# the noise still draws the coast. Inside a region, the lift fades from full,
# deeper than `rim`, to `outside` at its edge, so the relief has no step. Where
# two regions meet, the bigger lift wins. Runs before `LandWaterStep` (J154).
class_name RegionLiftStep
extends WorldgenStep

const PARAMS: Dictionary = {
	# How much a region rises: one number for every region, or a Dictionary of
	# region id -> its own lift, where a region left out keeps its relief.
	"lift":    { "type": "float", "default": 0.3 },
	"outside": { "type": "float", "default": 0.0 },
	# The share of a region, from its edge in, where its lift fades.
	"rim":     { "type": "float", "default": 0.5 },
}

func apply(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var regions: Dictionary = ctx.get("regions", {})
	var lift: Variant = _param(ctx, "lift")
	var outside: float = float(_param(ctx, "outside"))
	var rim: float = maxf(float(_param(ctx, "rim")), 0.001)
	var shift: Dictionary = {}
	for id: String in regions:
		var full: float = float((lift as Dictionary).get(id, 0.0)) if lift is Dictionary else float(lift)
		var cells: Dictionary = regions[id]
		for c: Vector2i in cells:
			var amount: float = lerpf(outside, full, smoothstep(0.0, rim, float(cells[c])))
			if not shift.has(c) or amount > float(shift[c]):
				shift[c] = amount
	for c: Vector2i in hexmap.coords:
		var e: float = float(hexmap.elevation[c]) + float(shift.get(c, outside))
		hexmap.elevation[c] = clampf(e, 0.0, 1.0)
