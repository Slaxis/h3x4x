# HexSurface — the ground of a map as a shape in space (docs/H3X4X.md, field): where each
# hexel stands, how high the ground is at any point, and the hexel a ray hits. It is made of
# the coords of the hexels and of their `HexRelief`, and it is data only: no node and no
# renderer, so a match with no window asks it what a window would.
#
# A hexel is flat-top and one unit of radius: its middle is at x `1.5 q` and z
# `√3 (r + q / 2)`, and y is up, `level` for each level of the relief. Side `k` looks at the
# neighbour of `Hex.DIRECTIONS[k]`, and corner `c` is the one after side `c`, as in
# `HexRelief`. The middle of a hexel, `core` of its radius, is flat at its own level: what
# stands on a hexel stands there. The ring around it meets the neighbours: it leans into a
# ramp, and ends in a wall at a cliff or at the end of the map.
class_name HexSurface
extends RefCounted

const SIDES: int = 6
const SQRT3: float = 1.7320508075688772

## How many hexels it has, and the relief it was made of.
var count: int = 0
var relief: HexRelief = null
## How high a level is, and the share of the radius that stays flat.
var level: float = 0.5
var core: float = 0.7
## Where the walls of the end of the map stand, a level under the lowest hexel, and how
## high the highest hexel is.
var lowest: float = 0.0
var highest: float = 0.0
## How far a ray walks between two looks at the ground.
var stride: float = 0.05
## How many columns and rows the hexels take, laid as a grid: see `cell`.
var cells: Vector2i = Vector2i.ZERO

var _centres: PackedVector2Array = PackedVector2Array()
var _cells: Array[Vector2i] = []
var _index: Dictionary = {}                                 # coord -> hexel
var _corner_ways: PackedVector2Array = PackedVector2Array() # corner -> where it is from the middle
var _side_ways: PackedVector2Array = PackedVector2Array()   # side -> where its middle is

# --- Tools ---

## The surface of a map: `coords` the axial coord of each hexel, in the order of the board,
## and their relief; `level` how high a level is, and `core` the share of the radius that
## stays flat.
static func make(coords: Array[Vector2i], of_relief: HexRelief, level_height: float = 0.5, flat_core: float = 0.7) -> HexSurface:
	var surface := HexSurface.new()
	surface.count = coords.size()
	surface.relief = of_relief
	surface.level = level_height
	surface.core = flat_core
	for k: int in SIDES:
		surface._corner_ways.append(Vector2.from_angle(deg_to_rad(-60.0 * k)))
		surface._side_ways.append(Vector2.from_angle(deg_to_rad(30.0 - 60.0 * k)) * (SQRT3 / 2.0))
	surface._centres.resize(surface.count)
	var low: int = 0
	var high: int = 0
	var first := Vector2i.ZERO
	var last := Vector2i.ZERO
	for h: int in surface.count:
		var coord: Vector2i = coords[h]
		surface._centres[h] = Vector2(1.5 * coord.x, SQRT3 * (coord.y + coord.x / 2.0))
		surface._index[coord] = h
		var cell := Vector2i(coord.x, coord.y + (coord.x - (coord.x & 1)) / 2)
		surface._cells.append(cell)
		var z: int = of_relief.level(h)
		if h == 0:
			low = z
			high = z
			first = cell
			last = cell
		low = mini(low, z)
		high = maxi(high, z)
		first = Vector2i(mini(first.x, cell.x), mini(first.y, cell.y))
		last = Vector2i(maxi(last.x, cell.x), maxi(last.y, cell.y))
	for h: int in surface.count:
		surface._cells[h] -= first
	surface.cells = last - first + Vector2i.ONE if surface.count > 0 else Vector2i.ZERO
	surface.lowest = float(low - 1) * level_height
	surface.highest = float(high) * level_height
	return surface

## The middle of a hexel on the ground, x and z.
func centre(h: int) -> Vector2:
	return _centres[h]

## Where what stands on a hexel stands: its middle, at its own level.
func top_of(h: int) -> Vector3:
	return Vector3(_centres[h].x, float(relief.level(h)) * level, _centres[h].y)

## A point of the flat middle of a hexel, `offset` from its centre in radii, x and z.
func on_core(h: int, offset: Vector2) -> Vector3:
	return Vector3(_centres[h].x + offset.x, float(relief.level(h)) * level, _centres[h].y + offset.y)

## A corner of a hexel, as high as the relief says.
func corner(h: int, c: int) -> Vector3:
	var at: Vector2 = _centres[h] + _corner_ways[posmod(c, SIDES)]
	return Vector3(at.x, relief.corner_height(h, posmod(c, SIDES)) * level, at.y)

## A corner of the flat middle of a hexel.
func core_corner(h: int, c: int) -> Vector3:
	var at: Vector2 = _centres[h] + _corner_ways[posmod(c, SIDES)] * core
	return Vector3(at.x, float(relief.level(h)) * level, at.y)

## The middle of a side of a hexel, as high as the relief says.
func side_middle(h: int, side: int) -> Vector3:
	var at: Vector2 = _centres[h] + _side_ways[posmod(side, SIDES)]
	return Vector3(at.x, relief.side_height(h, posmod(side, SIDES)) * level, at.y)

## The line of a side of a hexel over the ground: the corner before it, its middle and the
## corner after it. A border laid along it follows the ramp.
func edge_of(h: int, side: int) -> PackedVector3Array:
	return PackedVector3Array([corner(h, side - 1), side_middle(h, side), corner(h, side)])

## The cell of a hexel in a grid of `cells`, a column for each `q` and the rows straight:
## one pixel a hexel, for a picture of the map.
func cell(h: int) -> Vector2i:
	return _cells[h]

## The ground the hexels take, x and z.
func rect() -> Rect2:
	if count == 0:
		return Rect2()
	var area := Rect2(_centres[0], Vector2.ZERO)
	for h: int in count:
		area = area.expand(_centres[h])
	return area.grow_individual(1.0, SQRT3 / 2.0, 1.0, SQRT3 / 2.0)

## The triangles of the top of a hexel, three points each, facing up: its flat middle, and
## the ring that meets its neighbours.
func top_triangles(h: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var middle: Vector3 = top_of(h)
	for side: int in SIDES:
		var a: Vector3 = core_corner(h, side - 1)
		var b: Vector3 = core_corner(h, side)
		var m: Vector3 = side_middle(h, side)
		_face(out, middle, a, b, Vector3.UP)
		_face(out, a, corner(h, side - 1), m, Vector3.UP)
		_face(out, a, m, b, Vector3.UP)
		_face(out, b, m, corner(h, side), Vector3.UP)
	return out

## The triangles of the walls of a hexel, three points each, facing out: wherever a side
## stands above the ground across it, down to that ground, or to `lowest` where the map ends.
func wall_triangles(h: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for side: int in SIDES:
		var line: PackedVector3Array = edge_of(h, side)
		var under: Array[float] = [lowest, lowest, lowest]
		var other: int = relief.across(h, side)
		if other >= 0:
			var theirs: Vector3 = relief.profile(other, (side + 3) % SIDES) * level
			under = [theirs.z, theirs.y, theirs.x]
		var way := Vector3(_side_ways[side].x, 0.0, _side_ways[side].y)
		for i: int in 2:
			if line[i].y <= under[i] + 0.0001 and line[i + 1].y <= under[i + 1] + 0.0001:
				continue
			var foot_a := Vector3(line[i].x, minf(under[i], line[i].y), line[i].z)
			var foot_b := Vector3(line[i + 1].x, minf(under[i + 1], line[i + 1].y), line[i + 1].z)
			_face(out, line[i], line[i + 1], foot_b, way)
			_face(out, line[i], foot_b, foot_a, way)
	return out

## The hexel under a point of the ground, x and z; -1 off the map.
func hex_at(x: float, z: float) -> int:
	var q: float = x / 1.5
	return int(_index.get(Hex.round_axial(Vector2(q, z / SQRT3 - q / 2.0)), -1))

## How high the ground is at a point, x and z; `lowest` off the map.
func height_at(x: float, z: float) -> float:
	var h: int = hex_at(x, z)
	if h < 0:
		return lowest
	var own: float = float(relief.level(h)) * level
	var p: Vector2 = Vector2(x, z) - _centres[h]
	if p.length_squared() < 0.000001:
		return own
	var side: int = posmod(floori((60.0 - rad_to_deg(p.angle())) / 60.0), SIDES)
	var before: int = posmod(side - 1, SIDES)
	var line: Vector3 = relief.profile(h, side) * level
	var a: Vector2 = _corner_ways[before] * core
	var b: Vector2 = _corner_ways[side] * core
	var m: Vector2 = _side_ways[side]
	for part: Array in [
			[a, own, _corner_ways[before], line.x, m, line.y],
			[a, own, m, line.y, b, own],
			[b, own, m, line.y, _corner_ways[side], line.z]]:
		var w: Vector3 = _weights(p, part[0], part[2], part[4])
		if w.x >= -0.001 and w.y >= -0.001 and w.z >= -0.001:
			return w.x * float(part[1]) + w.y * float(part[3]) + w.z * float(part[5])
	return own

## Where a ray first hits the ground, from `origin` along `direction`; `Vector3.INF` when it
## hits none. It walks the ray by `stride` and closes in on the place, so it needs no
## physics and no renderer.
func strike(origin: Vector3, direction: Vector3) -> Vector3:
	var way: Vector3 = direction.normalized()
	if count == 0 or way.y >= -0.0001:
		return Vector3.INF
	var t: float = maxf(0.0, (highest + 0.01 - origin.y) / way.y)
	var end: float = (lowest - origin.y) / way.y
	var before: float = t
	while t <= end:
		if _under(origin + way * t):
			var low: float = before
			var high: float = t
			for _i: int in 16:
				var half: float = (low + high) / 2.0
				if _under(origin + way * half):
					high = half
				else:
					low = half
			return origin + way * high
		before = t
		t += stride
	return Vector3.INF

## The hexel a ray hits first; -1 when it hits none.
func pick(origin: Vector3, direction: Vector3) -> int:
	var at: Vector3 = strike(origin, direction)
	return hex_at(at.x, at.z) if at != Vector3.INF else -1

# --- Library ---

# Whether a point of space is in the ground: over a hexel, and no higher than it.
func _under(p: Vector3) -> bool:
	return hex_at(p.x, p.z) >= 0 and p.y <= height_at(p.x, p.z)

# A triangle added to `out` wound to face `toward`; one with no area is left out.
static func _face(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, toward: Vector3) -> void:
	var normal: Vector3 = (c - a).cross(b - a)
	if normal.length_squared() < 0.000000000001:
		return
	if normal.dot(toward) < 0.0:
		out.append_array([a, c, b])
	else:
		out.append_array([a, b, c])

# How much of each corner of a triangle a point is, on the ground; all three in 0 to 1
# when it is inside. A triangle with no area answers -1.
static func _weights(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector3:
	var den: float = (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
	if absf(den) < 0.000000001:
		return Vector3(-1.0, -1.0, -1.0)
	var u: float = ((b.y - c.y) * (p.x - c.x) + (c.x - b.x) * (p.y - c.y)) / den
	var v: float = ((c.y - a.y) * (p.x - c.x) + (a.x - c.x) * (p.y - c.y)) / den
	return Vector3(u, v, 1.0 - u - v)
