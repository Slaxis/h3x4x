# Hex — axial-coordinate math for hexagonal grids.
#
# A hex coordinate is a Vector2i: x = q, y = r (axial coordinates).
# Pure, static, allocation-light. No board or game state lives here —
# this is the spatial-math foundation of the H3X4X engine.
#
# Reference: Red Blob Games, "Hexagonal Grids".
class_name Hex

# The six axial directions, clockwise from east.
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
]

# --- Cube <-> axial conversion ---

static func to_cube(h: Vector2i) -> Vector3i:
	# Cube coordinates satisfy x + y + z == 0.
	return Vector3i(h.x, -h.x - h.y, h.y)

static func from_cube(c: Vector3i) -> Vector2i:
	return Vector2i(c.x, c.z)

# --- Distance ---

static func distance(a: Vector2i, b: Vector2i) -> int:
	# Cube-distance sum is always even (cube invariant), so the shift is
	# exact — and `>> 1` signals integer-by-design (avoids the warning).
	var d: Vector2i = a - b
	return (absi(d.x) + absi(d.y) + absi(d.x + d.y)) >> 1

# --- Neighbours ---

static func direction(index: int) -> Vector2i:
	return DIRECTIONS[posmod(index, 6)]

static func neighbor(h: Vector2i, dir_index: int) -> Vector2i:
	return h + direction(dir_index)

static func neighbors(h: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for d: Vector2i in DIRECTIONS:
		result.append(h + d)
	return result

# --- Areas ---

static func ring(center: Vector2i, radius: int) -> Array[Vector2i]:
	# The hexes exactly `radius` steps from `center`.
	var result: Array[Vector2i] = []
	if radius <= 0:
		if radius == 0:
			result.append(center)
		return result
	var h: Vector2i = center + DIRECTIONS[4] * radius
	for side: int in 6:
		for step: int in radius:
			result.append(h)
			h = neighbor(h, side)
	return result

static func spiral(center: Vector2i, radius: int) -> Array[Vector2i]:
	# Every hex within `radius`, ordered from the center outward.
	var result: Array[Vector2i] = [center]
	for r: int in range(1, maxi(radius, 0) + 1):
		result.append_array(ring(center, r))
	return result

static func area(center: Vector2i, radius: int) -> Array[Vector2i]:
	# Every hex within `radius` steps (a filled disc).
	var result: Array[Vector2i] = []
	for q: int in range(-radius, radius + 1):
		var r_lo: int = maxi(-radius, -q - radius)
		var r_hi: int = mini(radius, -q + radius)
		for r: int in range(r_lo, r_hi + 1):
			result.append(center + Vector2i(q, r))
	return result

# --- Lines & rounding ---

static func line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	# The hexes along the straight line from `a` to `b`, inclusive.
	var n: int = distance(a, b)
	var result: Array[Vector2i] = []
	if n == 0:
		result.append(a)
		return result
	# Nudge endpoints off hex edges so rounding is unambiguous.
	var ca: Vector3 = Vector3(to_cube(a)) + Vector3(1e-6, 1e-6, -2e-6)
	var cb: Vector3 = Vector3(to_cube(b)) + Vector3(1e-6, 1e-6, -2e-6)
	for i: int in range(n + 1):
		var t: float = float(i) / float(n)
		result.append(_round_cube(ca.lerp(cb, t)))
	return result

## A hex as a column and a row of a straight grid, the odd-q offset of flat-top hexes: a
## column for each `q`, and the odd columns half a row down. One cell a hex, for a picture
## of a map.
static func offset(h: Vector2i) -> Vector2i:
	return Vector2i(h.x, h.y + (h.x - (h.x & 1)) / 2)

static func round_axial(qr: Vector2) -> Vector2i:
	# Rounds fractional axial coordinates to the nearest hex.
	return _round_cube(Vector3(qr.x, -qr.x - qr.y, qr.y))

static func _round_cube(c: Vector3) -> Vector2i:
	var rx: int = roundi(c.x)
	var ry: int = roundi(c.y)
	var rz: int = roundi(c.z)
	var dx: float = absf(rx - c.x)
	var dy: float = absf(ry - c.y)
	var dz: float = absf(rz - c.z)
	if dx > dy and dx > dz:
		rx = -ry - rz
	elif dy > dz:
		ry = -rx - rz
	else:
		rz = -rx - ry
	return Vector2i(rx, rz)
