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
# The z of each hex when a step of the template cut it, from -3 to 3, as the arena
# does: Vector2i -> int. Empty, the game cuts the elevation itself (J155).
var levels: Dictionary = {}
# The water open to the sea, as the arena tells it from its lakes: Vector2i -> true (J155).
var salt: Dictionary = {}
# The heart of a region a step marked, as the lanes of an arena: region id -> Vector2i (J155).
var hearts: Dictionary = {}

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

# --- The map as data ---

# The fields of the hexes that `to_data` writes as lists, in the order of `coords`.
const FLOAT_FIELDS: Array[String] = ["elevation", "temperature", "humidity", "river_flow"]
const COLUMNS: Dictionary = {
	"land": TYPE_BOOL, "island_of": TYPE_INT, "topography": TYPE_STRING,
	"levels": TYPE_INT, "salt": TYPE_BOOL, "lakes": TYPE_BOOL,
}

# The map as plain data, for a game that keeps the maps it drew (J172): its size;
# each field of the hexes as a list in the order of `coords`, null where a hex has
# none, and an empty list when no hex has it; the regions, the landmasses and the
# peaks as their coordinates, x then y, one after the other; the hearts and the
# rivers, `[from x, from y, to x, to y, kind]`. The floats go as the bytes of 64-bit
# numbers in base64, NaN where a hex has none: a float written as text does not
# always read back to its last digit, and a map read back must be the very map that
# was drawn. `from_data` reads it back.
func to_data() -> Dictionary:
	var data: Dictionary = {
		"width": width, "height": height, "sea_level": _base64(PackedFloat64Array([sea_level])),
	}
	for field: String in FLOAT_FIELDS:
		var values: Dictionary = get(field)
		data[field] = _float_column(values)
	for field: String in COLUMNS:
		var values: Dictionary = get(field)
		data[field] = _column(values)
	var masses: Array = []
	for members: Array in islands:
		masses.append(_flat(members))
	data["islands"] = masses
	var cells: Dictionary = {}
	for id: String in regions:
		cells[id] = _flat(regions[id])
	data["regions"] = cells
	var marked: Dictionary = {}
	for id: String in hearts:
		marked[id] = _flat([hearts[id]])
	data["hearts"] = marked
	data["peaks"] = _flat(peaks)
	var edges: Array = []
	for edge: Dictionary in rivers:
		var from: Vector2i = edge["from"]
		var to: Vector2i = edge["to"]
		edges.append([from.x, from.y, to.x, to.y, int(edge["kind"])])
	data["rivers"] = edges
	return data

# The map `to_data` wrote, as it was drawn; null when the data is not one, such as
# a list of the hexes of another size, or floats torn off.
static func from_data(data: Dictionary) -> HexMap:
	var map := HexMap.new()
	map.width = int(data.get("width", 0))
	map.height = int(data.get("height", 0))
	if map.width < 1 or map.height < 1:
		return null
	map.coords = rect_coords(map.width, map.height)
	var count: int = map.coords.size()
	var level: PackedFloat64Array = _floats(String(data.get("sea_level", "")), 1)
	if level.size() != 1:
		return null
	map.sea_level = level[0]
	for field: String in FLOAT_FIELDS:
		var text: String = String(data.get(field, ""))
		var values: PackedFloat64Array = _floats(text, count)
		if values.size() != count and text != "":
			return null
		var read: Dictionary = {}
		for i: int in values.size():
			if not is_nan(values[i]):
				read[map.coords[i]] = values[i]
		map.set(field, read)
	for field: String in COLUMNS:
		var column: Array = data.get(field, [])
		if column.size() != count and not column.is_empty():
			return null
		var read: Dictionary = {}
		for i: int in column.size():
			if column[i] != null:
				read[map.coords[i]] = type_convert(column[i], int(COLUMNS[field]))
		map.set(field, read)
	for flat: Array in data.get("islands", []):
		map.islands.append(_coords(flat))
	var cells: Dictionary = data.get("regions", {})
	for id: String in cells:
		map.regions[id] = _coords(cells[id])
	var marked: Dictionary = data.get("hearts", {})
	for id: String in marked:
		map.hearts[id] = _coords(marked[id])[0]
	map.peaks = _coords(data.get("peaks", []))
	for edge: Array in data.get("rivers", []):
		map.rivers.append({
			"from": Vector2i(int(edge[0]), int(edge[1])), "to": Vector2i(int(edge[2]), int(edge[3])), "kind": int(edge[4]),
		})
	return map

func _column(field: Dictionary) -> Array:
	var out: Array = []
	if field.is_empty():
		return out
	out.resize(coords.size())
	for i: int in coords.size():
		if field.has(coords[i]):
			out[i] = field[coords[i]]
	return out

func _float_column(field: Dictionary) -> String:
	if field.is_empty():
		return ""
	var values := PackedFloat64Array()
	values.resize(coords.size())
	for i: int in coords.size():
		values[i] = float(field[coords[i]]) if field.has(coords[i]) else NAN
	return _base64(values)

static func _base64(values: PackedFloat64Array) -> String:
	return Marshalls.raw_to_base64(values.to_byte_array())

# The `count` floats of a text `_base64` wrote; none when it holds any other number
# of bytes.
static func _floats(text: String, count: int) -> PackedFloat64Array:
	if text == "":
		return PackedFloat64Array()
	var raw: PackedByteArray = Marshalls.base64_to_raw(text)
	if raw.size() != count * 8:
		return PackedFloat64Array()
	return raw.to_float64_array()

static func _flat(cells: Array) -> Array:
	var out: Array = []
	for c: Vector2i in cells:
		out.append(c.x)
		out.append(c.y)
	return out

static func _coords(flat: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for k: int in range(0, flat.size() - 1, 2):
		out.append(Vector2i(int(flat[k]), int(flat[k + 1])))
	return out
