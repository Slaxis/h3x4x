# ArenaField — the board of an arena as its steps and checks see it (J155): each
# hex by its index, with its centre, its neighbours and how far it lies from the
# map's edge; the relief the steps shape, in levels; where each hex falls on the
# 3x3 grid of the arena; and, once the steps are done, its z, the ring of the
# border and the side it belongs to. The first arena step makes it and keeps it in
# `ctx["field"]`, and the steps and checks after it share it.
#
# A level is a height in the units of z: 0 is the lowest land, 3 the mountain,
# and the waters lie below 0, the shallow, the deep and the trench. The bands are
# the landforms of the arena, from the trench (z -3) to the mountain (z 3).
class_name ArenaField
extends RefCounted

const LANDFORMS: Array[String] = ["trench", "deep", "shallow", "flat", "hills", "plateau", "mountain"]
# The level a block of each landform aims at: the middle of its band, and past it
# at the ends, so the relief a block draws reaches its z after the blending.
const TARGET: Array[float] = [-3.4, -2.2, -0.5, 0.5, 1.5, 2.7, 4.3]
const Z_LOW: int = -3
const FAR: int = 99999
# A flat-top hex column sits this far from the next, in rows: 1.5 / sqrt(3).
const COLUMN_STEP: float = 0.866

var n: int = 0
var coords: Array[Vector2i] = []
var index_of: Dictionary = {}
var nbrs: Array[PackedInt32Array] = []
var pos: PackedVector2Array = PackedVector2Array()   # the centre of each hex, in hexes
var edge: PackedFloat32Array = PackedFloat32Array()  # hexes from the nearest edge of the map
var across: float = 0.0
var centre: Vector2 = Vector2.ZERO
var cell: float = 1.0                                # the side of a block of the grid, in hexes
var geometry: String = ""                            # the geometry the warp drew
var warp_tries: int = 0
var warp_cut: float = 0.0
var blocks: Array = []                               # the 9 blocks: { key, level, shape, parts }
var g: PackedVector2Array = PackedVector2Array()     # where each hex falls on the grid, 0..3 a side
var npos: PackedVector2Array = PackedVector2Array()  # where each hex reads the noises of the land
var level: PackedFloat32Array = PackedFloat32Array() # the relief, in levels
var z: PackedInt32Array = PackedInt32Array()         # the z each hex ends at, -3..3
var rim: PackedByteArray = PackedByteArray()         # 1 on the ring of the border
var rim_blocks: bool = false                         # whether nobody walks the ring
var salt: PackedByteArray = PackedByteArray()        # 1 on the water open to the sea
var side: PackedInt32Array = PackedInt32Array()      # 1 side A, 2 side B, 0 the band between them
var block: PackedInt32Array = PackedInt32Array()     # the block of the grid, j * 3 + i, -1 outside
var lanes: Array[int] = []                           # the blocks on the axis of the split
var hearts: PackedInt32Array = PackedInt32Array()    # the heart of each lane, -1 when it has no land

# The field of a map: the one a step already made, or a new one from the map's
# levels, for a check that runs on a map no arena step drew.
static func of(hexmap: HexMap, ctx: Dictionary) -> ArenaField:
	if ctx.has("field"):
		return ctx["field"]
	var field := ArenaField.new()
	field.build(hexmap)
	for i: int in field.n:
		field.z[i] = int(hexmap.levels.get(field.coords[i], 0))
	ctx["field"] = field
	return field

func build(hexmap: HexMap) -> void:
	coords = hexmap.coords
	n = coords.size()
	across = float(maxi(hexmap.width - 1, 1)) * COLUMN_STEP
	centre = Vector2(across * 0.5, float(hexmap.height - 1) * 0.5 + 0.25)
	index_of.clear()
	for i: int in n:
		index_of[coords[i]] = i
	pos.resize(n)
	edge.resize(n)
	nbrs.clear()
	for i: int in n:
		var c: Vector2i = coords[i]
		var row: int = HexMap.row_of(c)
		pos[i] = Vector2(float(c.x) * COLUMN_STEP, float(row) + 0.5 * float(c.x & 1))
		edge[i] = float(mini(mini(c.x, hexmap.width - 1 - c.x), mini(row, hexmap.height - 1 - row)))
		var around := PackedInt32Array()
		for nb: Vector2i in Hex.neighbors(c):
			if index_of.has(nb):
				around.append(int(index_of[nb]))
		nbrs.append(around)
	g.resize(n)
	npos = pos.duplicate()
	level.resize(n)
	z.resize(n)
	rim.resize(n)
	salt.resize(n)
	side.resize(n)
	block.resize(n)
	block.fill(-1)

# The z of a level: the trench below -2.7, the deep below -1, the shallow below 0,
# and the land by its whole part, up to the mountain.
static func z_of_level(value: float) -> int:
	if value < -2.7:
		return -3
	if value < -1.0:
		return -2
	if value < 0.0:
		return -1
	return clampi(int(value), 0, 3)

# The level a landform aims at, by its name; NAN when the name is no landform.
static func target_of(landform: String) -> float:
	var at: int = LANDFORMS.find(landform)
	return TARGET[at] if at >= 0 else NAN

# Whether someone may stand on a hex: land, or the shallow for who swims, and never
# on a ring that blocks.
func standable(i: int, swim: bool) -> bool:
	if rim_blocks and rim[i] == 1:
		return false
	return z[i] >= 0 or (swim and z[i] == -1)

# Whether a hex is land someone may stand on.
func open_land(i: int) -> bool:
	return z[i] >= 0 and not (rim_blocks and rim[i] == 1)

# The steps from any of `from` to every hex, walking: a step joins neighbours one
# level apart at most. FAR where no walk arrives.
func walk_distances(from: PackedInt32Array, swim: bool) -> PackedInt32Array:
	var d := PackedInt32Array()
	d.resize(n)
	d.fill(FAR)
	var queue := PackedInt32Array()
	for at: int in from:
		if standable(at, swim) and d[at] != 0:
			d[at] = 0
			queue.append(at)
	var head: int = 0
	while head < queue.size():
		var at: int = queue[head]
		head += 1
		for nb: int in nbrs[at]:
			if d[nb] <= d[at] + 1 or not standable(nb, swim) or absi(z[nb] - z[at]) > 1:
				continue
			d[nb] = d[at] + 1
			queue.append(nb)
	return d

# How many hexes each hex lies from the nearest hex that `source` holds, over any
# hex; FAR when none does.
func hex_distances(source: Callable) -> PackedInt32Array:
	var d := PackedInt32Array()
	d.resize(n)
	d.fill(FAR)
	var queue := PackedInt32Array()
	for i: int in n:
		if source.call(i):
			d[i] = 0
			queue.append(i)
	var head: int = 0
	while head < queue.size():
		var at: int = queue[head]
		head += 1
		for nb: int in nbrs[at]:
			if d[nb] > d[at] + 1:
				d[nb] = d[at] + 1
				queue.append(nb)
	return d

# The open land of a side, by its number.
func side_land(which: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i: int in n:
		if side[i] == which and open_land(i):
			out.append(i)
	return out

# The open land of a lane, by its place among the lanes.
func lane_land(k: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if k >= lanes.size():
		return out
	for i: int in n:
		if block[i] == lanes[k] and rim[i] == 0 and open_land(i):
			out.append(i)
	return out
