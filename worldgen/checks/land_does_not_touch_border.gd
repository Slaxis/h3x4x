# LandDoesNotTouchBorder — invariant: no `land` cell sits at the map edge, so
# the sea closes the map. `tolerance_cells` allows up to N land cells on the
# border before failing.
class_name LandDoesNotTouchBorder
extends WorldgenCheck

const PARAMS: Dictionary = {
	"tolerance_cells": { "type": "int", "default": 0 },
}

func passes(hexmap: HexMap, ctx: Dictionary) -> bool:
	return _count_offenders(hexmap) <= int(_param(ctx, "tolerance_cells"))

func failure_message(hexmap: HexMap, ctx: Dictionary) -> String:
	return ("LandDoesNotTouchBorder: expected ≤%d land cells on border, got %d"
		% [int(_param(ctx, "tolerance_cells")), _count_offenders(hexmap)])

static func _count_offenders(hexmap: HexMap) -> int:
	var n: int = 0
	var last_col: int = hexmap.width - 1
	var last_row: int = hexmap.height - 1
	for coord: Vector2i in hexmap.coords:
		if not hexmap.is_land(coord):
			continue
		var row: int = HexMap.row_of(coord)
		if coord.x == 0 or coord.x == last_col or row == 0 or row == last_row:
			n += 1
	return n
