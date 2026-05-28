# HexMapGen — generates rectangular hex maps from a continent layout
# plus high-frequency peaky noise, with a hydrology-friendly altitude
# field. Pure H3X4X — produces a generic HexMap; the game paints
# biomes onto it.
#
# Pipeline:
#   1. ContinentLayout places N ellipses by shape (Guanabara / Noronha
#      / Peabiru) in pixel space.
#   2. Continental altitude per hex = max over foci of a smooth bump
#      whose radius derives from the ellipse axes. Two foci on an
#      elongated ellipse yield two peaks; near-circular ellipses
#      collapse to one. Overlap is allowed — istmus emerge naturally.
#   3. A peaky noise field (squared + truncated, ~30% amplitude) adds
#      coast roughness on continents and scatters lone islands at sea.
#   4. Sea level is chosen by percentile to hit a target land ratio
#      derived from the laser-temperature dial.
#   5. Climate: latitudinal temperature by hemisphere, altitude cooling,
#      humidity noise biased by laser temperature (hot laser ⇒ more
#      evaporation ⇒ wetter rain bands).
#   6. Connected-component island detection (sinks islands smaller
#      than `min_island`).
class_name HexMapGen

# Default starting orientation for rectangular maps.
const ORIENTATION_DEFAULT: int = HexLayout.FLAT_TOP

# Elevation smoothing — N relaxation passes after the raw altitude
# pass. Each tile keeps OWN_W of its altitude and pulls NB_W from the
# mean of its 6 neighbours. Effect: pixel-noise softens into graded
# slopes, sharp pinnacles round off, but continent silhouettes survive
# (the underlying bump is large relative to the noise being smoothed).
const SMOOTH_PASSES: int = 2
const SMOOTH_OWN_W: float = 0.60
const SMOOTH_NB_W: float = 0.40

# Builds a rectangular set of axial hex coordinates. Default is the
# flat-top "odd-q" offset layout; pass `HexLayout.POINTY_TOP` for the
# pointy-top "odd-r" layout.
static func rect_coords(width: int, height: int, orientation: int = ORIENTATION_DEFAULT) -> Array[Vector2i]:
	var coords: Array[Vector2i] = []
	if orientation == HexLayout.POINTY_TOP:
		for row: int in height:
			var row_offset: int = row >> 1
			for col: int in width:
				coords.append(Vector2i(col - row_offset, row))
	else:
		for col: int in width:
			var col_offset: int = col >> 1
			for row: int in height:
				coords.append(Vector2i(col, row - col_offset))
	return coords

# Continent-layout aware generation.
# Inputs:
#   shape            ContinentLayout.SHAPE_* (Guanabara / Noronha / Peabiru)
#   intensity        0=Baixa (1-3 continents)  1=Média (4-7)  2=Alta (no continents, scattered)
#   temperature_bias 0=Baixa (cool laser, oceanic, wet rain bands faint)
#                    1=Média
#                    2=Alta (hot laser, continental, intense rain)
#   hemisphere       0=Norte (top cold)  1=Trópico (middle hot)  2=Sul (top hot)
# Islands below `min_island` hexes are sunk back into the water.
static func generate(
	map_seed: int,
	width: int,
	height: int,
	shape: int = ContinentLayout.SHAPE_GUANABARA,
	intensity: int = 0,
	temperature_bias: int = 1,
	hemisphere: int = 2,
	orientation: int = ORIENTATION_DEFAULT,
	min_island: int = 3,
	map_gen: MapGen = null
) -> HexMap:
	var hexmap := HexMap.new()
	hexmap.width = maxi(width, 1)
	hexmap.height = maxi(height, 1)
	hexmap.coords = rect_coords(hexmap.width, hexmap.height, orientation)

	var i: int = clampi(intensity, 0, 2)
	var t: int = clampi(temperature_bias, 0, 2)
	var h_idx: int = clampi(hemisphere, 0, 2)

	# Continent count by intensity. Alta = 0 → archipelago-only world,
	# carried entirely by the peaky noise.
	const COUNT_RANGES: Array = [
		Vector2i(1, 3),    # Baixa
		Vector2i(4, 7),    # Média
		Vector2i(0, 0),    # Alta
	]
	var range_i: Vector2i = COUNT_RANGES[i]

	# Peaky noise amplitude (fraction of the continent peak). Higher on
	# Alta so the world still reads as something despite no continents.
	const NOISE_AMP: Array = [0.30, 0.35, 0.55]
	var noise_amp: float = float(NOISE_AMP[i])

	# Target land ratio, driven by the laser temperature.
	const LAND_RATIOS: Array = [0.35, 0.50, 0.70]
	var land_ratio: float = float(LAND_RATIOS[t])

	# Global temperature baseline per laser COR. Aligned with the
	# LASER panel display (IR=320K hot, VIS=285K temperate, UV=240K
	# ice). Calibrated so the Trópico equator (TEMP_BASES[cor] +
	# EQUATOR_OFFSET) lands at the user-anchored physical targets:
	#   IR  → equator avg ≈ 60°C (planet bakes)
	#   VIS → equator avg ≈ 40°C (temperate)
	#   UV  → equator avg ≈ 20°C (ionised atmosphere, dry magic)
	const TEMP_BASES: Array = [55.0, 35.0, 15.0]
	var temp_base: float = float(TEMP_BASES[t])

	# Humidity bias: hot laser ⇒ +rain everywhere; cold laser ⇒ drier.
	const HUM_BIASES: Array = [-15.0, 0.0, 15.0]
	var hum_bias: float = float(HUM_BIASES[t])

	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed

	# Pixel-space bounds of the rectangle — we place continents here
	# so the geometry is faithful in screen-space (not sheared by axial).
	var layout: HexLayout = HexLayout.make(orientation, Vector2(1.0, 1.0))
	var rect: Rect2 = _pixel_bounds(layout, hexmap.coords)

	var n_continents: int = rng.randi_range(range_i.x, range_i.y)
	var continents: Array[Dictionary] = ContinentLayout.place(shape, n_continents, rng, rect)
	var min_island_used: int = min_island

	# AoE-side override — if a MapGen is provided, replace the random
	# ellipse placement with the archetypal silhouette it dictates,
	# and clamp the noise / island-floor / land-ratio to the shape's
	# preferences.
	if map_gen != null:
		var plan: Dictionary = map_gen.plan(map_seed, intensity, rect)
		if plan.has("ellipses"):
			# The plan's ellipses come back as a generic Array; rebuild
			# the typed array so the rest of the pipeline keeps its
			# Array[Dictionary] guarantee.
			var planned: Array[Dictionary] = []
			for e: Variant in (plan["ellipses"] as Array):
				if e is Dictionary:
					planned.append(e as Dictionary)
			continents = planned
		if plan.has("noise_amp"):
			noise_amp = float(plan["noise_amp"])
		if plan.has("min_island"):
			min_island_used = int(plan["min_island"])
		if plan.has("land_ratio"):
			land_ratio = float(plan["land_ratio"])

	# Peak altitude per focus (jittered so multi-focus continents have
	# slightly uneven twin peaks).
	var focus_peaks: Array = []        # parallel to continents: Array[Vector2] of (peak_f1, peak_f2)
	for ellipse: Dictionary in continents:
		var p1: float = rng.randf_range(0.85, 1.05)
		var p2: float = rng.randf_range(0.85, 1.05)
		focus_peaks.append(Vector2(p1, p2))

	var noise := FastNoiseLite.new()
	noise.seed = map_seed ^ 0x6A09
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.18
	noise.fractal_octaves = 4

	# Low-frequency "ocean floor / lowland" noise — small amplitude,
	# never truncated. Its job is to give every hex a unique altitude
	# so the percentile-based sea level has something to bite on; it
	# also gives the open ocean some depth relief.
	var base_noise := FastNoiseLite.new()
	base_noise.seed = map_seed ^ 0x1F1F
	base_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	base_noise.frequency = 0.025
	base_noise.fractal_octaves = 3

	var hum_noise := FastNoiseLite.new()
	hum_noise.seed = map_seed ^ 0x5151
	hum_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	hum_noise.frequency = 0.06
	hum_noise.fractal_octaves = 3

	var height_f: float = maxf(float(hexmap.height), 1.0)

	# First pass: raw altitude per hex.
	var altitudes: Dictionary = {}
	for coord: Vector2i in hexmap.coords:
		var p: Vector2 = layout.hex_to_pixel(coord)
		var a_cont: float = _continent_altitude_at(p, continents, focus_peaks)

		var raw_n: float = noise.get_noise_2d(float(coord.x), float(coord.y))
		var peaky: float = maxf(raw_n, 0.0)
		peaky = peaky * peaky                                # square → emphasises peaks
		var truncated: float = maxf(peaky - 0.15, 0.0)       # clip the low end
		var a_noise: float = noise_amp * truncated

		# Small ambient relief in [0.02, 0.18] — keeps every hex at a
		# unique altitude so the percentile sea level is meaningful,
		# and gives the open ocean a depth gradient.
		var raw_b: float = base_noise.get_noise_2d(float(coord.x), float(coord.y))
		var a_base: float = 0.10 + 0.08 * raw_b

		altitudes[coord] = clampf(a_cont + a_noise + a_base, 0.0, 2.0)

	# Relaxation smoothing — softens the noise into graded slopes
	# *before* sea level is picked, so the land ratio still respects
	# `land_ratio` exactly via the percentile cut below.
	for _pass: int in SMOOTH_PASSES:
		var smoothed: Dictionary = {}
		for coord: Vector2i in hexmap.coords:
			var nb_sum: float = 0.0
			var nb_count: int = 0
			for nb: Vector2i in Hex.neighbors(coord):
				if altitudes.has(nb):
					nb_sum += float(altitudes[nb])
					nb_count += 1
			var own: float = float(altitudes[coord])
			var nb_avg: float = own if nb_count == 0 else nb_sum / float(nb_count)
			smoothed[coord] = SMOOTH_OWN_W * own + SMOOTH_NB_W * nb_avg
		altitudes = smoothed

	# Sea level by percentile: pick the threshold so `land_ratio` of
	# hexes sit at or above it.
	var sea_level: float = _percentile(altitudes.values(), 1.0 - land_ratio)

	# Second pass: write per-hex state.
	for coord: Vector2i in hexmap.coords:
		var elev: float = clampf(float(altitudes[coord]), 0.0, 1.0)

		var raw_h: float = hum_noise.get_noise_2d(float(coord.x), float(coord.y))
		var hum: float = clampf((raw_h + 1.0) * 50.0 + hum_bias, 0.0, 100.0)

		# Screen row for latitude — depends on orientation.
		var row_f: float
		if orientation == HexLayout.POINTY_TOP:
			row_f = float(coord.y)
		else:
			row_f = float(coord.y) + float(coord.x >> 1)
		var ny: float = clampf(row_f / height_f, 0.0, 1.0)   # 0 at top, 1 at bottom

		# Latitude is anchored on TWO global poles: the EQUATOR is the
		# hottest point on the planet (+EQUATOR_OFFSET) and the POLAR
		# caps are the coldest (POLAR_OFFSET). Each hemisphere choice
		# is a different *view* of the same planet:
		#   Norte   — pole at top (ny=0), equator at bottom (ny=1)
		#   Trópico — equator at centre (ny=0.5); edges sit at the
		#             tropic→temperate transition, NOT at the poles,
		#             so they land at the baseline (0 offset) rather
		#             than freezing
		#   Sul     — equator at top (ny=0), pole at bottom (ny=1)
		# With this anchoring "south of Norte" overlaps "north of
		# Trópico" overlaps "north of Sul" at the equator — the
		# hemispheres are slices that share the equator.
		const EQUATOR_OFFSET: float = 5.0
		const POLAR_OFFSET:   float = -20.0
		var lat_temp: float = 0.0
		match h_idx:
			0:                                          # Norte
				lat_temp = lerpf(POLAR_OFFSET, EQUATOR_OFFSET, ny)
			1:                                          # Trópico
				lat_temp = lerpf(EQUATOR_OFFSET, 0.0, absf(ny - 0.5) * 2.0)
			_:                                          # Sul
				lat_temp = lerpf(EQUATOR_OFFSET, POLAR_OFFSET, ny)

		var alt_cooling: float = -20.0 * elev
		var temp: float = clampf(temp_base + lat_temp + alt_cooling, 0.0, 100.0)

		hexmap.elevation[coord] = elev
		hexmap.temperature[coord] = temp
		hexmap.humidity[coord] = hum
		hexmap.land[coord] = elev >= sea_level
		hexmap.island_of[coord] = -1

	hexmap.sea_level = sea_level
	_detect_islands(hexmap, min_island_used)
	Hydrology.compute(hexmap)
	return hexmap

# --- altitude helpers ---

static func _continent_altitude_at(p: Vector2, continents: Array[Dictionary], focus_peaks: Array) -> float:
	var best: float = 0.0
	for idx: int in continents.size():
		var ellipse: Dictionary = continents[idx]
		var peaks: Vector2 = focus_peaks[idx]
		var a: float = float(ellipse["a"])
		var b: float = float(ellipse["b"])
		# Falloff radius proxy — the semi-minor axis is the right scale
		# (it controls how thick the dome is across the short axis).
		var falloff: float = maxf(b, 1.0)

		var d1: float = p.distance_to(ellipse["f1"])
		var d2: float = p.distance_to(ellipse["f2"])

		# Smooth bump per focus, the two combine by max so a long
		# elongated ellipse reads as two peaks with a saddle between.
		var h1: float = peaks.x * _bump(d1, falloff)
		var h2: float = peaks.y * _bump(d2, falloff)
		var h_local: float = maxf(h1, h2)

		# A gentle full-ellipse bonus keeps the body of long ellipses
		# above water even far from either focus.
		var d_ell: float = (d1 + d2) / (2.0 * maxf(a, 1.0))   # 1 at the ellipse boundary
		if d_ell < 1.0:
			var floor_height: float = 0.35 * peaks.x * (1.0 - d_ell)
			h_local = maxf(h_local, floor_height)

		if h_local > best:
			best = h_local
	return best

static func _bump(dist: float, falloff: float) -> float:
	# Smoothstep from 1 at the focus to 0 at `falloff`.
	var t: float = clampf(1.0 - dist / falloff, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _percentile(values: Array, p: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array = values.duplicate()
	sorted.sort()
	var idx: int = clampi(int(round(p * float(sorted.size() - 1))), 0, sorted.size() - 1)
	return float(sorted[idx])

static func _pixel_bounds(layout: HexLayout, coords: Array[Vector2i]) -> Rect2:
	if coords.is_empty():
		return Rect2()
	var first: Vector2 = layout.hex_to_pixel(coords[0])
	var rect := Rect2(first, Vector2.ZERO)
	for c: Vector2i in coords:
		rect = rect.expand(layout.hex_to_pixel(c))
	return rect

# --- island detection ---

static func _detect_islands(hexmap: HexMap, min_island: int) -> void:
	var in_map: Dictionary = {}
	for coord: Vector2i in hexmap.coords:
		in_map[coord] = true

	var raw: Array = []
	var visited: Dictionary = {}
	for start: Vector2i in hexmap.coords:
		if not hexmap.land.get(start, false) or visited.has(start):
			continue
		var members: Array[Vector2i] = []
		var queue: Array[Vector2i] = [start]
		visited[start] = true
		while not queue.is_empty():
			var c: Vector2i = queue.pop_back()
			members.append(c)
			for nb: Vector2i in Hex.neighbors(c):
				if in_map.has(nb) and hexmap.land.get(nb, false) and not visited.has(nb):
					visited[nb] = true
					queue.append(nb)
		raw.append(members)

	hexmap.islands = []
	for members: Array in raw:
		if members.size() >= min_island:
			hexmap.islands.append(members)
		else:
			for c: Vector2i in members:
				hexmap.land[c] = false
	for idx: int in hexmap.islands.size():
		for c: Vector2i in hexmap.islands[idx]:
			hexmap.island_of[c] = idx
