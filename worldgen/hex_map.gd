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

# Phase α schema — the natural archipelago. Each surface tile carries
# a terrain (material) and a topography (cap shape). Phase β features
# (forest, ruin, scrap_pile, etc.) and z-levels (column stacking,
# caves) layer on top in later iterations.
var terrain: Dictionary = {}      # Vector2i -> String (terrain id)
var topography: Dictionary = {}   # Vector2i -> String (topography id)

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

# Classify a landmass by its share of the total map. Mirrors the
# Civ-style archetype taxonomy:
#   continent     >4% of total tiles
#   subcontinent  1-4%
#   island        0.1-1%
#   islet         <0.1% (still ≥ MIN_ISLAND from generation)
const _CONTINENT_PCT:     float = 0.04
const _SUBCONTINENT_PCT:  float = 0.01
const _ISLAND_PCT:        float = 0.001

func classify_landmass(idx: int) -> String:
	if idx < 0 or idx >= islands.size():
		return ""
	var size: int = (islands[idx] as Array).size()
	var total: float = maxf(float(coords.size()), 1.0)
	var pct: float = float(size) / total
	if pct >= _CONTINENT_PCT:
		return "continent"
	elif pct >= _SUBCONTINENT_PCT:
		return "subcontinent"
	elif pct >= _ISLAND_PCT:
		return "island"
	return "islet"

# Aggregate statistics for worldgen feedback / debugging. Counts every
# (x,y) tile once, averages climate over the whole field and again
# over land only (where habitability is meaningful), tallies terrain
# and topography distributions, and surfaces the hydrology totals.
func stats() -> Dictionary:
	var total: int = coords.size()
	var land_count: int = 0
	var temp_sum: float = 0.0
	var hum_sum: float = 0.0
	var land_temp_sum: float = 0.0
	var land_hum_sum: float = 0.0
	var by_terrain: Dictionary = {}
	var by_topo: Dictionary = {}
	for c: Vector2i in coords:
		var t: float = float(temperature.get(c, 0.0))
		var h: float = float(humidity.get(c, 0.0))
		temp_sum += t
		hum_sum += h
		if land.get(c, false):
			land_count += 1
			land_temp_sum += t
			land_hum_sum += h
		var t_id: String = String(terrain.get(c, ""))
		by_terrain[t_id] = int(by_terrain.get(t_id, 0)) + 1
		var topo_id: String = String(topography.get(c, ""))
		by_topo[topo_id] = int(by_topo.get(topo_id, 0)) + 1
	var water_count: int = total - land_count
	var land_div: float = maxf(float(land_count), 1.0)
	var total_div: float = maxf(float(total), 1.0)
	# Landmass archetype breakdown — continent / subcontinent / island /
	# islet — so the test suite (and the player) can spot a degenerate
	# world ("Guanabara Baixa should give 1 continent + few islands,
	# not 12 islets and one bizarre blob").
	var by_landmass: Dictionary = {
		"continent":    0,
		"subcontinent": 0,
		"island":       0,
		"islet":        0,
	}
	for i: int in islands.size():
		var kind: String = classify_landmass(i)
		by_landmass[kind] = int(by_landmass.get(kind, 0)) + 1
	return {
		"total":         total,
		"land":          land_count,
		"water":         water_count,
		"land_pct":      100.0 * float(land_count) / total_div,
		"water_pct":     100.0 * float(water_count) / total_div,
		"avg_temp":      temp_sum / total_div,
		"avg_hum":       hum_sum / total_div,
		"avg_land_temp": land_temp_sum / land_div,
		"avg_land_hum":  land_hum_sum / land_div,
		"by_terrain":    by_terrain,
		"by_topography": by_topo,
		"by_landmass":   by_landmass,
		"islands":       islands.size(),
		"rivers":        rivers.size(),
		"lakes":         lakes.size(),
		"peaks":         peaks.size(),
	}
