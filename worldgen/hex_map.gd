# HexMap — the data of a generated hex map: a rectangular field of hex
# coordinates with per-hex elevation, climate (temperature, humidity), a
# land/water split, the detected landmasses (islands), and the
# hydrology layer (rivers, lakes, peaks). Pure data, no rendering.
# Generic H3X4X.
class_name HexMap
extends RefCounted

# River kinds — used by both Hydrology and the renderer.
enum { RIVER_STREAM, RIVER_RIVER }

var width: int = 0
var height: int = 0
var coords: Array[Vector2i] = []

var elevation: Dictionary = {}    # Vector2i -> float (0..1)
var temperature: Dictionary = {}  # Vector2i -> float (0..100)
var humidity: Dictionary = {}     # Vector2i -> float (0..100)
var land: Dictionary = {}         # Vector2i -> bool
var island_of: Dictionary = {}    # Vector2i -> int (island index, -1 if water)
var islands: Array = []           # Array of Array[Vector2i] — one per landmass

# Hydrology — populated by Hydrology.compute().
var rivers: Array = []            # Array of { from: Vector2i, to: Vector2i, kind: int }
var lakes: Dictionary = {}        # Vector2i -> bool (closed-basin sinks)
var peaks: Array[Vector2i] = []   # local altitude maxima on land

# Sea level used to produce the land/water split — handy for downstream
# colouring or debug.
var sea_level: float = 0.0

func island_count() -> int:
	return islands.size()

func is_land(coord: Vector2i) -> bool:
	return land.get(coord, false)
