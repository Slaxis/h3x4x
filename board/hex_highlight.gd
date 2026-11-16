# HexHighlight — draws the hovered and selected hex outlines on top of a
# HexBoard. A cheap separate canvas, so changing the selection does not
# force the whole board to redraw. Given the `board`, an outline sits on the
# top of the hex's column (J170). Generic H3X4X.
class_name HexHighlight
extends Node2D

var layout: HexLayout = HexLayout.new()
var board: HexBoard = null   # the columns whose tops the outlines sit on; none, the ground
var hover_color: Color = Color(1.0, 1.0, 1.0, 0.22)
var select_color: Color = Color(1.0, 0.95, 0.6, 0.95)

var _hover: Vector2i = Vector2i.ZERO
var _has_hover: bool = false
var _selected: Vector2i = Vector2i.ZERO
var _has_selected: bool = false

func set_hover(coord: Vector2i, has: bool) -> void:
	if not has and not _has_hover:
		return
	if has and _has_hover and coord == _hover:
		return
	_hover = coord
	_has_hover = has
	queue_redraw()

func set_selected(coord: Vector2i, has: bool) -> void:
	_selected = coord
	_has_selected = has
	queue_redraw()

func _draw() -> void:
	if _has_hover and not (_has_selected and _hover == _selected):
		_outline(_hover, hover_color, 2.0)
	if _has_selected:
		_outline(_selected, select_color, 4.0)

func _outline(coord: Vector2i, color: Color, width: float) -> void:
	var pts: PackedVector2Array = layout.corners(coord)
	var lift := Vector2(0.0, board.lift_of(coord) if board != null else 0.0)
	var ring := PackedVector2Array()
	for corner: Vector2 in pts:
		ring.append(corner - lift)
	ring.append(ring[0])
	draw_polyline(ring, color, width, true)
