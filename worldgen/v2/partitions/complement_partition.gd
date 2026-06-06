# ComplementPartition — partitions the map as "every cell NOT in
# another region's mask". The natural pair for any positive-shape
# partition (LineCutPartition's coast → ComplementPartition for land).
#
# When `within` is set, the complement is computed RELATIVE to that
# parent region instead of the whole map. E.g. `of: "babilonia",
# within: "inner"` → every inner cell not in babilonia = pao_de_acucar.
# This is how nested splits (a sub-cut within an outer cut) get
# expressed cleanly.
#
# Both `of` (and `within` when set) must refer to regions whose masks
# have ALREADY been computed this attempt — declare them BEFORE this
# one in the blueprint's regions list.
class_name ComplementPartition
extends RegionPartition

const PARAMS: Dictionary = {
	"of":     { "type": "string", "default": "", "required": true },
	"within": { "type": "string", "default": "" },
}

func partition(hexmap: HexMap, ctx: Dictionary, _rng: RandomNumberGenerator) -> Dictionary:
	var of_id: String = String(_param(ctx, "of"))
	if of_id == "":
		push_error("ComplementPartition: missing required 'of' parameter")
		return {}
	var region_masks: Dictionary = ctx.get("region_masks", {})
	if not region_masks.has(of_id):
		push_error("ComplementPartition: region '%s' has not been partitioned yet (declare it BEFORE this one in the blueprint)" % of_id)
		return {}
	var other: Dictionary = region_masks[of_id]
	# Pick source cells: parent region when `within` is set, otherwise
	# the whole map.
	var source_cells: Array = hexmap.coords
	var within: String = String(_param(ctx, "within"))
	if within != "":
		if not region_masks.has(within):
			push_error("ComplementPartition: within='%s' not found in region_masks" % within)
			return {}
		source_cells = (region_masks[within] as Dictionary).keys()
	var mask: Dictionary = {}
	for coord_v: Variant in source_cells:
		if not other.has(coord_v):
			mask[coord_v] = true
	return mask
