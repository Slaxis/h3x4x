# HexMap — the data of a generated hex map: a rectangular field of hex
# coordinates with per-hex elevation, climate (temperature, humidity), a
# land/water split, the detected landmasses (islands), and the
# hydrology layer (rivers, lakes, peaks). Pure data, no rendering.
# Generic H3X4X.
class_name HexMap
extends RefCounted

# River kinds — used by Hydrology to tag emitted edges with a relative
# strength (kept for backward-compat with debug code; the renderer
# reads width from `river_cells` instead). RIVER_RIVER is the brawnier
# of the two; RIVER_STREAM is the lighter end.
enum { RIVER_STREAM, RIVER_RIVER }

# River widths — read by the renderer to pick the matching mask atlas.
# Three tiers in escalation:
#   • RIACHO     — small stream, thin line
#   • RIO        — normal river, medium body
#   • CAUDALOSO  — mighty river, thick body
const RIVER_WIDTH_RIACHO:    String = "riacho"
const RIVER_WIDTH_RIO:       String = "rio"
const RIVER_WIDTH_CAUDALOSO: String = "caudaloso"

# River contents — what's actually flowing in the channel. Worldgen
# mutates content as the river crosses contaminating biomes (a clean
# stream entering a Lamaçal Químico emerges as `poluida` downstream;
# a river passing through a Pântano emerges as `pantano` water).
#   • LIMPA   — pristine water, default
#   • PANTANO — swamp-tinted water (entered/exited a marsh)
#   • POLUIDA — toxic-polluted water (crossed mud/lamacal/swamp pollution)
#   • CINZA   — ash-saturated water (crossed a queimada)
#   • LAVA    — molten lava (volcanic origin)
const RIVER_CONTENT_LIMPA:         String = "limpa"
const RIVER_CONTENT_PANTANO:       String = "pantano"
const RIVER_CONTENT_POLUIDA:       String = "poluida"
const RIVER_CONTENT_CINZA:         String = "cinza"
const RIVER_CONTENT_VERY_POLLUTED: String = "very_polluted"
const RIVER_CONTENT_LAVA:          String = "lava"

# River cell kinds — drives the renderer to pick the right atlas.
#   • NORMAL    — mask-based (default), 64 variantes (6-bit edge mask)
#   • NASCENTE  — bolinha + pedras + spoke pra aresta
#   • FOZ       — triângulo do centro pros 3 pontos da aresta (delta)
#   • CACHOEIRA — sinaliza que apex_z > 0; renderer escolhe top/meio/base
#                  conforme o z_hexel do layer
const RIVER_KIND_NORMAL:    String = "normal"
const RIVER_KIND_NASCENTE:  String = "nascente"
const RIVER_KIND_FOZ:       String = "foz"
const RIVER_KIND_CACHOEIRA: String = "cachoeira"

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
# (ruin, scrap_pile, etc.) layer on top in later iterations.
var terrain: Dictionary = {}      # Vector2i -> String (terrain id at z=0)
var topography: Dictionary = {}   # Vector2i -> String (topography id at z=0)

# Vegetation overlay — Colonization-style tier assigned per coord by
# the module worldgen (`_paint_vegetation`). Values are "low", "high",
# or "gigantic". Only overlay-eligible flats (tundra/plains/grassland/
# savannah/scrubland/swamp) ever carry "high" or "gigantic"; everything
# else is "low" (or absent — readers should default to "low"). The
# resolved biome name (e.g. "Mata Atlântica" for grassland+high) is
# looked up via the VegetationDef catalogue, not stored here.
var vegetation: Dictionary = {}   # Vector2i -> String (tier)

# Pollution overlay — post-apocalyptic feature placed by the module
# worldgen (`_place_pollution`). Each entry is a single hex with one
# pollution type id (e.g. "lixao", "dunas_vidro", "mancha_oleo")
# matching a `PollutionDef` catalogue entry. Density scales with the
# laser intensity: weak lasers leave the surface mostly clean,
# strong lasers saturate every compatible biome with its pollution
# variant. Renders as a topographic-style artifact on top of the
# base + vegetation; the resolved name + educational lore are
# resolved through PollutionDef.
var pollution: Dictionary = {}    # Vector2i -> String (pollution type id)

# Phase α.2 schema — sparse z-level overrides for everything that
# isn't the default surface (z=0) + bedrock below + air above. Layout
# is a column dict: `column[coord]` is a `Dictionary[int z, Hexel]`
# where Hexel is `{ "terrain": id, "topography": id }`. "Hexel" =
# hexagonal volume cell — the hex-grid analogue of the Minecraft
# voxel, fitting our prism geometry. Only stored when the hexel
# differs from the implicit default for its z (rock below, air
# above). z=0 is *also* mirrored here when explicitly written by
# worldgen, but readers should fall back to `terrain` / `topography`
# for z=0 to keep the surface API cheap.
#
# Conventions for non-surface levels:
#   z = +3  sky level — pure air above every peak, the realm of
#           flying creatures and aerial bases
#   z = +2  apex of tall peaks (the highest a mountain can rise)
#   z = +1  short peak apex / tall peak body
#   z =  0  surface (mirrored in `terrain` / `topography`)
#   z = -1  shallow mines / cave systems under continents
#   z = -2  deep ocean bases / mid-crust
#   z = -3  abyssal trench — lightless high-pressure floor of the
#           deepest ocean, the spawning ground of trench monsters
var column: Dictionary = {}       # Vector2i -> Dictionary[int z, Voxel]

const Z_MIN: int =  -3
const Z_MAX: int =  +3

# Hydrology — populated by Hydrology.compute().
var rivers: Array = []            # Array of { from: Vector2i, to: Vector2i, kind: int }
# Per-cell flow accumulation from the hydrology pass — kept around so
# downstream passes can derive river width from the flow values
# (more flow = larger channel). Same units as the hydrology thresholds
# (rainfall weight units). Only river-bearing cells are populated.
var river_flow: Dictionary = {}   # Vector2i -> float
var lakes: Dictionary = {}        # Vector2i -> bool (closed-basin sinks)
var peaks: Array[Vector2i] = []   # local altitude maxima on land
# Cells along a river whose source is a `lava` hex — populated by
# the module worldgen *after* hydrology. RiverLayers reads this so
# a volcanic spring keeps flowing as lava all the way downstream
# (until the chain dies in the sea or a lake), instead of switching
# back to water the moment the river leaves the lava cell itself.
var lava_river_cells: Dictionary = {}

# Per-cell river data — built by the module worldgen from `rivers`,
# `pollution`, and biome crossings. The renderer reads ONLY this dict
# (not `rivers`) so width / content / waterfall info can vary per cell
# independent of the edge graph. Each entry:
#   {
#     width:        String ("riacho"|"rio"|"caudaloso"),
#     content:      String ("limpa"|"pantano"|"poluida"|"cinza"|"lava"),
#     mask:         int    (6-bit edge mask, same encoding as before),
#     is_waterfall: bool   (cascade marker for z-transition cells),
#     apex_z:       int    (source z-level — 0 for surface rivers, >0
#                           for mountain-spring / volcano sources),
#   }
var river_cells: Dictionary = {}    # Vector2i -> Dictionary as above

# Volcano cores placed by the module worldgen as a *feature pass*
# (analogous to how `ContinentLayout` places island ellipses). Each
# entry is a peak hex whose surface gets a lava crater, whose apex
# voxel is lava, and whose downstream rivers flow as lava through
# `lava_river_cells`. Stored as a set so paint passes can override
# in O(1).
var volcanoes: Dictionary = {}

# Sea level used to produce the land/water split — handy for downstream
# colouring or debug.
var sea_level: float = 0.0

func island_count() -> int:
	return islands.size()

func is_land(coord: Vector2i) -> bool:
	return land.get(coord, false)

# Vegetation tier at `coord`, defaulting to "low" when absent.
# Callers reach the resolved biome name (e.g. "Mata Atlântica" for
# grassland+high) by combining `terrain[coord]` + `vegetation_at(coord)`
# through a VegetationDef lookup.
func vegetation_at(coord: Vector2i) -> String:
	return String(vegetation.get(coord, "low"))

# Pollution type at `coord`, or "" when the hex is clean. Callers
# look the id up in PollutionDef to surface the resolved name + lore.
func pollution_at(coord: Vector2i) -> String:
	return String(pollution.get(coord, ""))

# --- z-level access ---------------------------------------------------------

# Returns the terrain id at `(coord, z)` or "" if the voxel is
# absent (air above / unrendered below). z=0 always reads from the
# fast surface dict; non-zero z reads the sparse column override.
func terrain_at(coord: Vector2i, z: int = 0) -> String:
	if z == 0:
		return String(terrain.get(coord, ""))
	if not column.has(coord):
		return ""
	var col: Dictionary = column[coord]
	if not col.has(z):
		return ""
	return String((col[z] as Dictionary).get("terrain", ""))

# Returns the topography id at `(coord, z)` or "" when absent.
func topography_at(coord: Vector2i, z: int = 0) -> String:
	if z == 0:
		return String(topography.get(coord, ""))
	if not column.has(coord):
		return ""
	var col: Dictionary = column[coord]
	if not col.has(z):
		return ""
	return String((col[z] as Dictionary).get("topography", ""))

# Writes a hexel into the sparse column overlay. Out-of-range
# z-levels (outside `[Z_MIN, Z_MAX]`) are silently dropped — the
# player has no way to navigate to them, so writing there would
# orphan content that never renders.
func set_hexel(coord: Vector2i, z: int, hexel_terrain: String, hexel_topography: String = "flat") -> void:
	if z < Z_MIN or z > Z_MAX:
		return
	if not column.has(coord):
		column[coord] = {}
	(column[coord] as Dictionary)[z] = {
		"terrain":    hexel_terrain,
		"topography": hexel_topography,
	}

# Resolves the *visible* terrain at `(coord, z)`. Reads the column
# override first, then falls back to natural defaults so the player
# always sees *something* underground / underwater instead of empty
# space:
#   • z = 0           — the surface dict (the natural archipelago).
#   • z < 0, land     — solid rock (the continental crust).
#   • z < 0, water    — the same water terrain (we're still inside
#                       the ocean column above the seabed).
#   • z > 0           — empty (air; the column rises above the
#                       surface only where an override explicitly
#                       places a voxel — peaks, sky platforms).
func effective_terrain(coord: Vector2i, z: int) -> String:
	if column.has(coord):
		var col: Dictionary = column[coord]
		if col.has(z):
			return String((col[z] as Dictionary).get("terrain", ""))
	if z == 0:
		return String(terrain.get(coord, ""))
	if z < 0:
		if land.get(coord, false):
			# One-layer subsurface substrate: at z=-1 some surface
			# materials extend a tier down (sand dunes carry sand,
			# wetlands sit on mud, volcanos hold a magma chamber).
			# Everything else, and everything at z=-2 or deeper,
			# is bedrock.
			if z == -1:
				var surf_land: String = String(terrain.get(coord, ""))
				if _SUBSURFACE_SUBSTRATE.has(surf_land):
					return String(_SUBSURFACE_SUBSTRATE[surf_land])
			return "rock"
		var surf: String = String(terrain.get(coord, ""))
		if surf == "":
			return ""
		# Water depth model — each surface kind sits over a column of
		# water some `depth` z-levels thick. Below that thickness the
		# floor (sand) appears, and below the floor it's bedrock.
		# `lava` is treated as an essentially-bottomless volcanic
		# pipe (never reaches the floor in our [-2, +2] range).
		var depth: int = int(_WATER_DEPTH.get(surf, 1))
		if -z < depth:
			return surf            # still inside the water column
		if -z == depth:
			return String(_WATER_FLOOR_BY_SURFACE.get(surf, _WATER_FLOOR_DEFAULT))
		return "rock"              # below the seabed — bedrock
	# z > 0 — empty cells above the surface are "solid_air", a
	# translucent atmospheric veil. Stacking levels of solid_air
	# creates the multi-layer fog effect when the camera is up
	# above the surface.
	return "solid_air"

# How many z-levels deep each water surface extends before the
# seabed appears. Picked so shallow_water bottoms out at z=-1 and
# ocean at z=-2 inside our playable [-2, +2] range; deep_water and
# lava sit in columns the player can't reach the floor of yet.
const _WATER_DEPTH: Dictionary = {
	"shallow_water": 1,
	"ocean":         2,
	"deep_water":    3,    # bottoms out at z=-3 as the abyssal trench floor
	"trench":        99,   # the trench itself is bottomless inside the playable range
	"frozen_water":  1,
	"lava":          99,
}
# Per-surface floor material. Shallow seas + frozen polar ice end on
# a sandy seabed; deep ocean ends on the lightless trench floor (a
# distinct terrain so the visual reads as a different ecological
# zone, not just more sand).
const _WATER_FLOOR_BY_SURFACE: Dictionary = {
	"shallow_water": "sand",
	"ocean":         "sand",
	"deep_water":    "trench",
	"frozen_water":  "sand",
}
const _WATER_FLOOR_DEFAULT: String = "sand"

# One-tier subsurface substrate. Surface biomes that *aren't* pure
# vegetation extend their material one z-level down (dune sand
# carries sand, a bog floor is mud, a volcano hides a magma chamber,
# a swamp sits on saturated sediment). Everything else (grass /
# scrubland / ice / rock / etc.) just hits bedrock right away at
# z=-1. Below z=-1 every land column is bedrock.
const _SUBSURFACE_SUBSTRATE: Dictionary = {
	"sand":  "sand",
	"mud":   "mud",
	"swamp": "mud",
	"lava":  "lava",
}

# Resolves the visible topography at `(coord, z)`. The defaults are
# semantically chosen so the *solid block* slot the maker reserves
# at variant 0 fires everywhere the cell is actually monolithic
# rock — subterranean bedrock, the seabed, the rock pillar of a
# surface peak — without having to write column overrides for
# every cell. Water columns and atmosphere stay `flat` so their
# noisy variants still wave.
func effective_topography(coord: Vector2i, z: int) -> String:
	if column.has(coord):
		var col: Dictionary = column[coord]
		if col.has(z):
			return String((col[z] as Dictionary).get("topography", ""))
	if z == 0:
		var topo: String = String(topography.get(coord, ""))
		# A surface peak is the foot of a mountain pillar at z=0 —
		# render it as a solid block. The apex (the actual "peak"
		# cap icon) sits one or two levels up via column overrides.
		return "solid" if topo == "peak" else topo
	if z < 0:
		# Geological substrates read as monolithic blocks (no
		# climate jitter), so any *non-water* material gets the
		# `solid` topo. Water columns stay `flat` so the wave UV
		# warp still moves; air above the surface is `flat` so the
		# solid_air translucency composes its fog cleanly.
		var below_terrain: String = effective_terrain(coord, z)
		if below_terrain == "rock" or below_terrain == "sand" \
		or below_terrain == "mud" or below_terrain == "lava":
			return "solid"
		return "flat"
	return "flat"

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
