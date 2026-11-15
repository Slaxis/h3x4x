# HexMap — the data of a generated hex map: a rectangular field of flat-top
# hexes with per-hex elevation, climate (temperature, humidity), a land/water
# split, the detected landmasses, and the hydrology layer (rivers, lakes,
# peaks). Pure data, no rendering. Generic H3X4X.
class_name HexMap
extends RefCounted

# River strength, tagged by Hydrology on each edge it emits.
enum { RIVER_STREAM, RIVER_RIVER }

var width: int = 0
var height: int = 0
var coords: Array[Vector2i] = []

var elevation: Dictionary = {}    # Vector2i -> float (0..1)
var temperature: Dictionary = {}  # Vector2i -> float (0..100)
var humidity: Dictionary = {}     # Vector2i -> float (0..100)
var land: Dictionary = {}         # Vector2i -> bool
var island_of: Dictionary = {}    # Vector2i -> int (island index, -1 if water)
var islands: Array = []           # Array of Array[Vector2i], one per landmass
var topography: Dictionary = {}   # Vector2i -> String (flat, plateau, round, peak)
var sea_level: float = 0.0
# The regions of the template that drew the map: id -> Array[Vector2i], its cells (J154).
var regions: Dictionary = {}

# Filled by Hydrology.compute().
var rivers: Array = []            # Array of { from: Vector2i, to: Vector2i, kind: int }
var river_flow: Dictionary = {}   # Vector2i -> float, river cells only
var lakes: Dictionary = {}        # Vector2i -> bool (closed-basin sinks)
var peaks: Array[Vector2i] = []   # local altitude maxima on land

# Axial coordinates of a `width` by `height` rectangle: `width` columns of
# `height` flat-top hexes each, in the odd-q offset layout.
static func rect_coords(p_width: int, p_height: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for col: int in p_width:
		var col_offset: int = col >> 1
		for row: int in p_height:
			result.append(Vector2i(col, row - col_offset))
	return result

# The on-screen row of an axial coordinate, the inverse of `rect_coords`.
# The column needs no such help: it is `coord.x`.
static func row_of(coord: Vector2i) -> int:
	return coord.y + (coord.x >> 1)

func is_land(coord: Vector2i) -> bool:
	return land.get(coord, false)

func island_count() -> int:
	return islands.size()

# Flood-fills the land into landmasses: fills `islands` and `island_of`, and
# sinks every landmass smaller than `min_island`.
func detect_islands(min_island: int) -> void:
	var in_map: Dictionary = {}
	for coord: Vector2i in coords:
		in_map[coord] = true

	var found: Array = []
	var visited: Dictionary = {}
	for start: Vector2i in coords:
		if not is_land(start) or visited.has(start):
			continue
		var members: Array[Vector2i] = []
		var queue: Array[Vector2i] = [start]
		visited[start] = true
		while not queue.is_empty():
			var c: Vector2i = queue.pop_back()
			members.append(c)
			for nb: Vector2i in Hex.neighbors(c):
				if in_map.has(nb) and is_land(nb) and not visited.has(nb):
					visited[nb] = true
					queue.append(nb)
		found.append(members)

	islands = []
	for members: Array in found:
		if members.size() >= min_island:
			islands.append(members)
		else:
			for c: Vector2i in members:
				land[c] = false
	for idx: int in islands.size():
		for c: Vector2i in islands[idx]:
			island_of[c] = idx

# Summary of the map, for tests and reports.
func stats() -> Dictionary:
	var land_count: int = 0
	for c: Vector2i in coords:
		if is_land(c):
			land_count += 1
	var total: int = coords.size()
	return {
		"total":    total,
		"land":     land_count,
		"land_pct": 100.0 * float(land_count) / float(maxi(total, 1)),
		"islands":  islands.size(),
		"rivers":   rivers.size(),
		"lakes":    lakes.size(),
		"peaks":    peaks.size(),
	}
