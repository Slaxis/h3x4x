# PeakValleyInRange — invariant: the two TOP peaks of the map have a
# valley of [min, max] hex cells BETWEEN their visible footprints.
# Valley = hex_distance(peak1, peak2) − 2 × peak_radius_cells.
#
# Use this to guarantee a "1v1" duel-style map: peaks need to be CLOSE
# enough that the players can engage, FAR enough that each has a
# defensible mountain core. Without this check, an attempt can land
# focos at almost any distance the ellipse geometry allows.
#
# `peak_radius_cells` is the visible footprint radius (the chunk that
# reads as "the mountain"), NOT the full gaussian falloff radius from
# the bump — typically smaller. Treat it as a tuning knob: if you
# want a generous mountain plus a tiny valley, raise it.
#
# Peak selection: takes the first 2 entries from `hexmap.peaks_by_tag`
# (the runner / PeaksAtFociStep stash). If fewer than 2 peaks exist,
# the check is N/A (returns false; falls through to a retry).
class_name PeakValleyInRange
extends WorldgenCheck

const PARAMS: Dictionary = {
	"min_valley_cells":   { "type": "int", "default": 4 },
	"max_valley_cells":   { "type": "int", "default": 18 },
	"peak_radius_cells":  { "type": "int", "default": 8 },
	# Optional: restrict to specific peak tags (e.g. ["pao_de_acucar",
	# "morro_da_urca"]). When empty, the first two peak coords found
	# in hexmap.peaks_by_tag are used.
	"peak_tags":          { "type": "array", "default": [] },
}

func passes(_hexmap: HexMap, ctx: Dictionary) -> bool:
	var peaks: Array[Vector2i] = _gather_peaks(ctx)
	if peaks.size() < 2:
		return false
	var valley: int = _valley(peaks[0], peaks[1], int(_param(ctx, "peak_radius_cells")))
	return valley >= int(_param(ctx, "min_valley_cells")) and valley <= int(_param(ctx, "max_valley_cells"))

func failure_message(_hexmap: HexMap, ctx: Dictionary) -> String:
	var peaks: Array[Vector2i] = _gather_peaks(ctx)
	if peaks.size() < 2:
		return "PeakValleyInRange: needs ≥2 peaks; found %d in ctx.peaks_by_tag" % peaks.size()
	var d: int = Hex.distance(peaks[0], peaks[1])
	var r: int = int(_param(ctx, "peak_radius_cells"))
	var valley: int = _valley(peaks[0], peaks[1], r)
	return ("PeakValleyInRange: expected valley in [%d, %d] cells, got %d (dist=%d, peak_radius=%d)"
		% [int(_param(ctx, "min_valley_cells")), int(_param(ctx, "max_valley_cells")),
		   valley, d, r])

static func _valley(p1: Vector2i, p2: Vector2i, peak_radius: int) -> int:
	return maxi(0, Hex.distance(p1, p2) - 2 * peak_radius)

# Reads peak coords out of ctx["peaks_by_tag"] (stashed by
# PeaksAtFociStep). When `peak_tags` is set, follows it in order;
# otherwise grabs the first peak from the first two distinct tags
# (deterministic order from the Dictionary iteration). Returns the
# first 2 coords found.
func _gather_peaks(ctx: Dictionary) -> Array[Vector2i]:
	var by_tag: Dictionary = ctx.get("peaks_by_tag", {})
	var out: Array[Vector2i] = []
	if by_tag.is_empty():
		return out
	var tags_filter: Array = _param(ctx, "peak_tags") as Array
	if tags_filter.is_empty():
		# Iterate the dictionary; take 1st coord from each tag.
		for tag_v: Variant in by_tag:
			var bucket: Array = by_tag[tag_v]
			if not bucket.is_empty():
				out.append(bucket[0])
			if out.size() >= 2:
				break
	else:
		for tag_v: Variant in tags_filter:
			var tag: String = String(tag_v)
			if not by_tag.has(tag):
				continue
			var bucket: Array = by_tag[tag]
			if not bucket.is_empty():
				out.append(bucket[0])
			if out.size() >= 2:
				break
	return out
