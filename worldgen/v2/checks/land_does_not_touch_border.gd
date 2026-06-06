# LandDoesNotTouchBorder — invariant: no `land` cell sits at the map
# edge. Guarantees the continent is fully surrounded by water visually
# ("agua ao redor"). Useful when the blueprint defines an outer water
# region via partition — if a land cell escapes to the border, either
# the partition's outer_ratio is too low or its noise pushed land into
# the frame.
#
# `tolerance_cells` allows up to N land cells on the border before
# failing — set to 0 for strict "must be a closed island".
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
	var w: int = hexmap.width
	var h: int = hexmap.height
	for coord: Vector2i in hexmap.coords:
		if not hexmap.land.get(coord, false):
			continue
		if coord.x == 0 or coord.x == w - 1 or coord.y == 0 or coord.y == h - 1:
			n += 1
	return n
