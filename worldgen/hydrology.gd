# Hydrology — turns an elevation+humidity field into rivers and lakes.
# Pure H3X4X. Mutates the HexMap in place: fills `rivers`, `lakes`,
# `peaks`.
#
# Algorithm:
#   1. Per land hex h, flow_to[h] = the lowest neighbor.
#      If no lower neighbor exists (all 6 are land and higher), h is a
#      closed-basin sink → lake.
#   2. Accumulate flow: each land hex contributes a rainfall weight
#      proportional to its humidity. We walk hexes in altitude-descending
#      order so every upstream weight has reached `flow_to[h]` by the
#      time we visit h.
#   3. Hexes whose accumulation crosses `stream_threshold` emit a river
#      edge `from → flow_to`; crossing `river_threshold` upgrades the
#      edge to RIVER_RIVER. River edges include the discharge edge into
#      the sea (a river mouth).
#   4. Local altitude maxima on land are stored as `peaks` (for future
#      use — debug, peak overlays, etc.).
class_name Hydrology

# Each hex contributes 0.5 + humidity/100 to flow accumulation. So
# weights range from 0.5 (parched) to 1.5 (saturated), and a humid
# laser world naturally grows more rivers without retuning thresholds.
static func compute(hexmap: HexMap, stream_threshold: float = 12.0, river_threshold: float = 40.0) -> void:
	hexmap.rivers = []
	hexmap.lakes = {}
	hexmap.peaks = []

	if hexmap.coords.is_empty():
		return

	var in_map: Dictionary = {}
	for coord: Vector2i in hexmap.coords:
		in_map[coord] = true

	# Flow direction + sinks + peaks.
	var flow_to: Dictionary = {}        # Vector2i -> Vector2i (target)
	for coord: Vector2i in hexmap.coords:
		if not hexmap.land.get(coord, false):
			continue
		var here_e: float = float(hexmap.elevation.get(coord, 0.0))
		var best: Vector2i = coord
		var best_e: float = here_e
		var any_neighbor: bool = false
		for nb: Vector2i in Hex.neighbors(coord):
			if not in_map.has(nb):
				continue
			any_neighbor = true
			var nb_e: float = float(hexmap.elevation.get(nb, 0.0))
			if nb_e < best_e:
				best_e = nb_e
				best = nb
		if best == coord:
			# No lower neighbor. If the hex sits on the map edge with
			# off-map neighbors, treat it as discharging off-map. Else
			# it's a closed-basin sink → lake.
			if any_neighbor:
				hexmap.lakes[coord] = true
			# No flow_to entry — accumulation terminates here.
		else:
			flow_to[coord] = best

		# Local max → peak. Strict: no neighbor with equal or higher elevation.
		var is_peak: bool = true
		for nb2: Vector2i in Hex.neighbors(coord):
			if not in_map.has(nb2):
				continue
			if float(hexmap.elevation.get(nb2, 0.0)) >= here_e:
				is_peak = false
				break
		if is_peak:
			hexmap.peaks.append(coord)

	# Order land hexes by altitude descending so accumulation can be
	# done in a single pass.
	var land_hexes: Array[Vector2i] = []
	for coord: Vector2i in hexmap.coords:
		if hexmap.land.get(coord, false):
			land_hexes.append(coord)
	land_hexes.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return float(hexmap.elevation[a]) > float(hexmap.elevation[b])
	)

	# Per-hex rainfall + accumulation.
	var accumulate: Dictionary = {}     # Vector2i -> float
	for coord: Vector2i in land_hexes:
		var hum: float = float(hexmap.humidity.get(coord, 50.0))
		accumulate[coord] = 0.5 + hum / 100.0

	for coord: Vector2i in land_hexes:
		if not flow_to.has(coord):
			continue
		var dest: Vector2i = flow_to[coord]
		var carried: float = float(accumulate[coord])
		if hexmap.land.get(dest, false):
			accumulate[dest] = float(accumulate.get(dest, 0.0)) + carried
		# If dest is water (river mouth), the carry is "released" — no
		# further accumulation needed beyond this segment.

	# Emit river edges.
	for coord: Vector2i in land_hexes:
		if not flow_to.has(coord):
			continue
		var flow_value: float = float(accumulate[coord])
		if flow_value < stream_threshold:
			continue
		var kind: int = HexMap.RIVER_RIVER if flow_value >= river_threshold else HexMap.RIVER_STREAM
		hexmap.rivers.append({
			"from": coord,
			"to": flow_to[coord],
			"kind": kind,
		})
