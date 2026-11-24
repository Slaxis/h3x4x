# HexHighlight — draws the hovered and selected hex outlines on top of a
# HexBoard. A cheap separate canvas, so changing the selection does not
# force the whole board to redraw. Given the `board`, an outline sits on the
# top of the hex's column (J170). Each is a HexRing, pixel art, `hover_width`
# and `select_width` pixels of the board wide, and as many of the screen from
# afar (J259). Generic H3X4X.
class_name HexHighlight
extends Node2D

var layout: HexLayout = HexLayout.new()
var board: HexBoard = null   # the columns whose tops the outlines sit on; none, the ground
var hover_color: Color = Color(1.0, 1.0, 1.0, 0.5)    # a rim of whole pixels, seen at half (J259)
var select_color: Color = Color(1.0, 0.95, 0.6, 0.95)
var hover_width: int = 1     # in whole pixels of the board (J259)
var select_width: int = 2

var _hover: Vector2i = Vector2i.ZERO
var _has_hover: bool = false
var _selected: Vector2i = Vector2i.ZERO
var _has_selected: bool = false
var _ring: HexRing = null
var _steps: int = 1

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

# From afar the rims are drawn wider, so a change of the zoom draws them again.
func _process(_delta: float) -> void:
	var steps: int = HexRing.steps_of(self)
	if steps != _steps:
		_steps = steps
		queue_redraw()

func _draw() -> void:
	if _has_hover and not (_has_selected and _hover == _selected):
		_outline(_hover, hover_color, hover_width)
	if _has_selected:
		_outline(_selected, select_color, select_width)

func _outline(coord: Vector2i, color: Color, width: int) -> void:
	if _ring == null or _ring.layout != layout:
		_ring = HexRing.new(layout)
	_ring.draw(self, coord, board.lift_of(coord) if board != null else 0.0, width, color)
