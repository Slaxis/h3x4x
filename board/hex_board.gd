# HexBoard — draws a board of flat-colored hex tiles, top-down.
#
# No tile outlines: tiles are filled and slightly inflated so that
# neighbours sharing a color merge into a single uniform region. The
# hex grid only shows as the boundary where the color changes.
# Generic H3X4X — feed it a coordinate -> Color map.
class_name HexBoard
extends Node2D

var layout: HexLayout = HexLayout.new()
var seam: float = 1.0   # outward inflation (px) so same-color tiles fuse

var _tiles: Dictionary = {}  # Vector2i -> Color

func set_tiles(tiles: Dictionary) -> void:
	_tiles = tiles
	queue_redraw()

func tile_count() -> int:
	return _tiles.size()

# Pixel-space bounding box of all tiles, padded by one hex.
func bounds() -> Rect2:
	if _tiles.is_empty():
		return Rect2()
	var rect := Rect2()
	var first := true
	for coord: Vector2i in _tiles:
		var c: Vector2 = layout.hex_to_pixel(coord)
		if first:
			rect = Rect2(c, Vector2.ZERO)
			first = false
		else:
			rect = rect.expand(c)
	return rect.grow(maxf(layout.size.x, layout.size.y))

func _draw() -> void:
	for coord: Vector2i in _tiles:
		draw_colored_polygon(layout.corners(coord, seam), _tiles[coord])
