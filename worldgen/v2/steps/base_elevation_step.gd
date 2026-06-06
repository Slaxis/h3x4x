# BaseElevationStep — initialises hexmap.elevation with a uniform
# baseline + a low-amplitude noise field. Every later geometry step
# (Coastline, PeaksAtFoci, Islets, …) writes ON TOP of this baseline.
#
# IMPORTANT — noise here is TEXTURE, not topology. With v2's shape-
# function pipeline, land/water is decided by `LandWaterStep` in
# `source: "outer_mask"` mode. The base must sit ABOVE the eventual
# `sea_level_fallback` (typically 0.42 = CoastlineStep.cut_elevation)
# and the noise amplitude must be small enough that no inner cell
# crosses sea_level — otherwise the legacy percentile mode would
# produce pixelated single-cell islands. See `docs/worldgen-v2.md
# §Shape decides, noise textures`.
#
# Defaults follow [Glusoft + Red Blob Games + Godot tutorials]:
#   • base       = 0.50  (between sea_level 0.42 and HILL_THRESHOLD 0.60)
#   • noise_amp  = 0.04  (inner oscillates 0.46–0.54 — stays plains/grass,
#                          never reaches hill or sea_level)
#   • noise_freq = 0.02  (~50-cell wavelength; large smooth swells,
#                          NOT high-frequency pixel noise)
#   • octaves    = 4     (standard FBM)
class_name BaseElevationStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"base":   { "type": "float", "default": 0.50 },
	# noise = {
	#   "amp":     float,    # peak-to-peak amplitude around base
	#   "freq":    float,    # spatial frequency (Perlin)
	#   "octaves": int,      # fractal detail
	#   "clip":    string,   # "none" (default), "above", or "below"
	# }
	# `clip` controls direction of variation around base:
	#   • "above" — only allows the noise to go DOWN (positive noise
	#                clipped to 0). Used to carve trenches without
	#                accidentally raising base cells into land.
	#   • "below" — only allows the noise to go UP. Used to raise
	#                hill texture without ever pulling base cells
	#                below sea_level.
	#   • "none"  — symmetric ± amp variation around base (default).
	"noise":  { "type": "dict",  "default": {} },
}

func apply(hexmap: HexMap, ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var base: float       = float(_param(ctx, "base"))
	var noise_cfg: Dictionary = _param(ctx, "noise") as Dictionary
	var noise_amp: float  = float(noise_cfg.get("amp", 0.04))
	var noise_clip: String = String(noise_cfg.get("clip", "none")).to_lower()
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	# Perlin (vs Simplex) per the Glusoft Godot tutorial default; the
	# visual difference for terrain heightmaps is negligible but Perlin
	# composes more predictably with the LineCutPartition noise.
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = float(noise_cfg.get("freq", 0.02))
	noise.fractal_octaves = int(noise_cfg.get("octaves", 4))
	for coord: Vector2i in hexmap.coords:
		var n: float = noise.get_noise_2d(float(coord.x), float(coord.y))
		var delta: float = n * noise_amp
		# Apply clip — see PARAMS.noise.clip comment.
		match noise_clip:
			"above":
				delta = minf(delta, 0.0)
			"below":
				delta = maxf(delta, 0.0)
			_:
				pass
		hexmap.elevation[coord] = clampf(base + delta, 0.0, 1.0)
