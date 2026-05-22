# HexLayout — converts hex coordinates to and from pixel space.
#
# Holds the orientation, hex size, and pixel origin of a concrete grid.
# Pair it with `Hex` (pure coordinate math) to place a board on screen.
class_name HexLayout
extends RefCounted

enum Orientation { POINTY_TOP, FLAT_TOP }

const _SQRT3: float = 1.7320508075688772

var orientation: Orientation = Orientation.POINTY_TOP
var size: Vector2 = Vector2(32.0, 32.0)   # hex radius in pixels (x, y)
var origin: Vector2 = Vector2.ZERO

func _init(p_orientation: Orientation = Orientation.POINTY_TOP, p_size: Vector2 = Vector2(32.0, 32.0), p_origin: Vector2 = Vector2.ZERO) -> void:
	orientation = p_orientation
	size = p_size
	origin = p_origin

func hex_to_pixel(h: Vector2i) -> Vector2:
	var px: float
	var py: float
	if orientation == Orientation.POINTY_TOP:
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
	if orientation == Orientation.POINTY_TOP:
		q = _SQRT3 / 3.0 * pt.x - 1.0 / 3.0 * pt.y
		r = 2.0 / 3.0 * pt.y
	else:
		q = 2.0 / 3.0 * pt.x
		r = -1.0 / 3.0 * pt.x + _SQRT3 / 3.0 * pt.y
	return Hex.round_axial(Vector2(q, r))

func corners(h: Vector2i) -> PackedVector2Array:
	# The six pixel corners of the hex, for drawing.
	var center: Vector2 = hex_to_pixel(h)
	var points: PackedVector2Array = PackedVector2Array()
	var start_deg: float = -30.0 if orientation == Orientation.POINTY_TOP else 0.0
	for i: int in 6:
		var angle: float = deg_to_rad(start_deg + 60.0 * float(i))
		points.append(center + Vector2(size.x * cos(angle), size.y * sin(angle)))
	return points
