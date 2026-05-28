# HexRivers — draws the hydrology layer on top of a HexBoard.
# A separate Node2D so changing selection or hover never invalidates
# the (more expensive) board redraw.
#
# Feed it `rivers` (the HexMap.rivers array) plus a HexLayout. Each
# entry is `{ from: Vector2i, to: Vector2i, kind: int }` — the segment
# is drawn from the midpoint of the shared edge between the two hexes
# to the centre of `to`, so rivers visibly "live on" hex boundaries.
class_name HexRivers
extends Node2D

const STREAM_COLOR: Color = Color(0.55, 0.78, 0.92, 0.85)
const RIVER_COLOR: Color = Color(0.35, 0.55, 0.82, 0.95)
const STREAM_WIDTH: float = 1.6
const RIVER_WIDTH: float = 2.8

var layout: HexLayout = HexLayout.new()
var _rivers: Array = []

func set_rivers(rivers: Array) -> void:
	_rivers = rivers
	queue_redraw()

func _draw() -> void:
	for edge: Dictionary in _rivers:
		var from_c: Vector2 = layout.hex_to_pixel(edge["from"])
		var to_c: Vector2 = layout.hex_to_pixel(edge["to"])
		var mid: Vector2 = (from_c + to_c) * 0.5
		var is_river: bool = int(edge.get("kind", HexMap.RIVER_STREAM)) == HexMap.RIVER_RIVER
		var col: Color = RIVER_COLOR if is_river else STREAM_COLOR
		var w: float = RIVER_WIDTH if is_river else STREAM_WIDTH
		# Two halves: from hex centre to shared edge midpoint, then on
		# to the destination centre. Visually identical to a straight
		# segment for adjacent hexes, but keeps the midpoint API ready
		# for later routing (curves, junctions).
		draw_line(from_c, mid, col, w, true)
		draw_line(mid, to_c, col, w, true)
