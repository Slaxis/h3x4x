# HexLayout — converts hex coordinates to and from pixel space.
#
# Holds the orientation, hex size, and pixel origin of a concrete grid.
# Pair it with `Hex` (pure coordinate math) to place a board on screen.
# Build one with `HexLayout.make(...)` or `HexLayout.new()` + properties.
class_name HexLayout
extends RefCounted

enum { POINTY_TOP, FLAT_TOP }

const _SQRT3: float = 1.7320508075688772

var orientation: int = POINTY_TOP
var size: Vector2 = Vector2(32.0, 32.0)   # hex radius in pixels (x, y)
var origin: Vector2 = Vector2.ZERO

static func make(p_orientation: int, p_size: Vector2, p_origin: Vector2 = Vector2.ZERO) -> HexLayout:
	var hl := HexLayout.new()
	hl.orientation = p_orientation
	hl.size = p_size
	hl.origin = p_origin
	return hl

func hex_to_pixel(h: Vector2i) -> Vector2:
	var px: float
	var py: float
	if orientation == POINTY_TOP:
		px = size.x * (_SQRT3 * float(h.x) + _SQRT3 / 2.0 * float(h.y))
		py = size.y * (3.0 / 2.0 * float(h.y))
	else:
		px = size.x * (3.0 / 2.0 * float(h.x))
		py = size.y * (_SQRT3 / 2.0 * float(h.x) + _SQRT3 * float(h.y))
	return Vector2(px, py) + origin

func pixel_to_hex(p: Vector2) -> Vector2i:
	var pt: Vector2 = (p - origin) / size
	var q: float
	var r: float
	if orientation == POINTY_TOP:
		q = _SQRT3 / 3.0 * pt.x - 1.0 / 3.0 * pt.y
		r = 2.0 / 3.0 * pt.y
	else:
		q = 2.0 / 3.0 * pt.x
		r = -1.0 / 3.0 * pt.x + _SQRT3 / 3.0 * pt.y
	return Hex.round_axial(Vector2(q, r))

## A pixel as a column and a row of the straight grid of `Hex.offset`, with fractions: where
## it falls on a picture of one cell a hex. For flat-top hexes.
func pixel_to_cell(p: Vector2) -> Vector2:
	var pt: Vector2 = (p - origin) / size
	var q: float = 2.0 / 3.0 * pt.x
	var r: float = -1.0 / 3.0 * pt.x + _SQRT3 / 3.0 * pt.y
	return Vector2(q, r + (q - float(roundi(q) & 1)) / 2.0)

# The six pixel corners of the hex, for drawing. `inflate` pushes the
# corners outward by that many pixels — a small positive value makes
# neighbouring tiles overlap so a filled board has no hairline seams.
func corners(h: Vector2i, inflate: float = 0.0) -> PackedVector2Array:
	var center: Vector2 = hex_to_pixel(h)
	var points: PackedVector2Array = PackedVector2Array()
	var start_deg: float = -30.0 if orientation == POINTY_TOP else 0.0
	var rx: float = size.x + inflate
	var ry: float = size.y + inflate
	for i: int in 6:
		var angle: float = deg_to_rad(start_deg + 60.0 * float(i))
		points.append(center + Vector2(rx * cos(angle), ry * sin(angle)))
	return points
