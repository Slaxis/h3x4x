# HexRelief — how the hexels of a map meet (docs/H3X4X.md, field): from the level of each
# hexel and its neighbours, what each of its six sides is, level ground, a ramp, a cliff or
# the end of the map, and how high the middle of each side and each corner stand, in
# levels. Two hexels at most `step` levels apart join by a ramp, which climbs from one to
# the other; further apart, the higher one shows a wall. It is drawing only: it knows no
# rule, no Thing and no screen, and whoever draws the board reads it.
#
# The sides go in the order of `Hex.DIRECTIONS`, as the neighbours of the board do, and
# corner `c` is the one after side `c`, between it and side `c + 1`: of a `HexLayout`'s
# `corners`, the one of index `-c`, counted around.
#
# At a corner three hexels meet. Those of them a ramp or level ground ties together, one
# to the next, stand at the same height there, the mean of their levels, so the ground
# closes with no crack; a cliff between two of them pinches out at a corner a third
# hexel ramps both into.
class_name HexRelief
extends RefCounted

## What a side is: the map ends there, level ground, a ramp, a cliff.
enum { EDGE, FLAT, RAMP, CLIFF }

const SIDES: int = 6

# --- Data ---

## How many hexels the map has, and how many levels apart two still join by a ramp.
var count: int = 0
var step: int = 1

var _z: PackedInt32Array = PackedInt32Array()
var _neighbors: PackedInt32Array = PackedInt32Array()
var _joins: PackedByteArray = PackedByteArray()        # hexel * 6 + side
var _sides: PackedFloat32Array = PackedFloat32Array()  # hexel * 6 + side, the height of its middle
var _corners: PackedFloat32Array = PackedFloat32Array() # hexel * 6 + corner

# --- Tools ---

## The relief of a map: `z` the level of each hexel, `neighbors` six a hexel in the order
## of `Hex.DIRECTIONS`, -1 off the map, and `ramp_step` how many levels a ramp climbs.
static func make(z: PackedInt32Array, neighbors: PackedInt32Array, ramp_step: int = 1) -> HexRelief:
	var relief := HexRelief.new()
	relief.count = z.size()
	relief.step = maxi(ramp_step, 0)
	relief._z = z
	relief._neighbors = neighbors
	relief._reckon()
	return relief

## The level of a hexel.
func level(h: int) -> int:
	return _z[h]

## The hexel across a side, -1 off the map.
func across(h: int, side: int) -> int:
	return _neighbors[h * SIDES + posmod(side, SIDES)]

## What a side of a hexel is: `EDGE`, `FLAT`, `RAMP` or `CLIFF`.
func join(h: int, side: int) -> int:
	return _joins[h * SIDES + posmod(side, SIDES)]

## Whether the ground goes on across a side, level or by a ramp.
func joined(h: int, side: int) -> bool:
	var what: int = join(h, side)
	return what == FLAT or what == RAMP

## Whether a hexel shows a wall on a side: the map ends there, or it stands on the high
## side of a cliff. The low side shows none: the wall is the high hexel's.
func walled(h: int, side: int) -> bool:
	var what: int = join(h, side)
	return what == EDGE or (what == CLIFF and _z[h] > _z[across(h, side)])

## How high the middle of a side stands, in levels: halfway to the hexel across when the
## ground goes on, and the hexel's own level when it does not.
func side_height(h: int, side: int) -> float:
	return _sides[h * SIDES + posmod(side, SIDES)]

## How high a corner of a hexel stands, in levels: corner `c` is the one after side `c`.
func corner_height(h: int, corner: int) -> float:
	return _corners[h * SIDES + posmod(corner, SIDES)]

## A side from end to end, in levels: the corner before it, its middle, and the corner after.
func profile(h: int, side: int) -> Vector3:
	return Vector3(corner_height(h, side - 1), side_height(h, side), corner_height(h, side))

## How many meetings of two hexels there are of each kind, each counted once:
## `{ FLAT: n, RAMP: n, CLIFF: n, EDGE: n }`, the edges the sides the map ends on.
func tally() -> Dictionary:
	var out: Dictionary = { EDGE: 0, FLAT: 0, RAMP: 0, CLIFF: 0 }
	for h: int in count:
		for side: int in SIDES:
			var other: int = _neighbors[h * SIDES + side]
			if other < 0 or other > h:
				out[_joins[h * SIDES + side]] += 1
	return out

# --- Library ---

func _reckon() -> void:
	_joins.resize(count * SIDES)
	_sides.resize(count * SIDES)
	_corners.resize(count * SIDES)
	for h: int in count:
		for side: int in SIDES:
			var other: int = _neighbors[h * SIDES + side]
			var what: int = _meet(h, other)
			_joins[h * SIDES + side] = what
			var tied: bool = what == FLAT or what == RAMP
			_sides[h * SIDES + side] = (float(_z[h]) + float(_z[other])) / 2.0 if tied else float(_z[h])
	for h: int in count:
		for corner: int in SIDES:
			_corners[h * SIDES + corner] = _corner(h, corner)

# What the meeting of two hexels is.
func _meet(a: int, b: int) -> int:
	if a < 0 or b < 0:
		return EDGE
	var apart: int = absi(_z[a] - _z[b])
	if apart == 0:
		return FLAT
	return RAMP if apart <= step else CLIFF

func _tied(a: int, b: int) -> bool:
	var what: int = _meet(a, b)
	return what == FLAT or what == RAMP

# The height of the corner after a side: the mean of the levels of the hexels that meet
# there and that the ground ties to this one, straight or through the third.
func _corner(h: int, corner: int) -> float:
	var b: int = _neighbors[h * SIDES + corner]
	var c: int = _neighbors[h * SIDES + (corner + 1) % SIDES]
	var with_b: bool = _tied(h, b)
	var with_c: bool = _tied(h, c)
	if _tied(b, c):
		with_b = with_b or with_c
		with_c = with_b
	var total: float = float(_z[h])
	var among: float = 1.0
	if with_b:
		total += float(_z[b])
		among += 1.0
	if with_c:
		total += float(_z[c])
		among += 1.0
	return total / among
