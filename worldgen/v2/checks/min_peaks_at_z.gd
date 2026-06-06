# MinPeaksAtZ — invariant: at least `min_count` peaks reach apex_z ≥ Z.
# Used by Pão de Açúcar (z=2 ≥ 1, z=1 ≥ 2) to guarantee both peaks are
# visible at their target heights.
class_name MinPeaksAtZ
extends WorldgenCheck

const PARAMS: Dictionary = {
	"z":         { "type": "int", "default": 2 },
	"min_count": { "type": "int", "default": 1 },
}

func passes(hexmap: HexMap, ctx: Dictionary) -> bool:
	return _count(hexmap, int(_param(ctx, "z"))) >= int(_param(ctx, "min_count"))

func failure_message(hexmap: HexMap, ctx: Dictionary) -> String:
	var z: int = int(_param(ctx, "z"))
	var min_n: int = int(_param(ctx, "min_count"))
	return ("MinPeaksAtZ: expected ≥%d peaks with apex_z ≥ %d, got %d"
		% [min_n, z, _count(hexmap, z)])

# Counts peaks whose apex_z is at least `z`. A peak's apex_z is the
# highest z-level with topography == "peak" in its column overlay
# (1 for short peaks, 2 for tall peaks). Surface-only peak counts as
# z=1 by convention.
static func _count(hexmap: HexMap, z: int) -> int:
	var n: int = 0
	for coord_v: Variant in hexmap.topography:
		var coord: Vector2i = coord_v
		if String(hexmap.topography[coord]) != "peak":
			continue
		var apex_z: int = _apex_z(hexmap, coord)
		if apex_z >= z:
			n += 1
	return n

static func _apex_z(hexmap: HexMap, coord: Vector2i) -> int:
	if not hexmap.column.has(coord):
		return 1
	var col: Dictionary = hexmap.column[coord]
	var highest: int = 1
	for z_v: Variant in col.keys():
		var z: int = z_v
		if z <= 0:
			continue
		var hexel: Dictionary = col[z]
		if String(hexel.get("topography", "")) == "peak":
			if z > highest:
				highest = z
	return highest
