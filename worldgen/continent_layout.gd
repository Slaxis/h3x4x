# ContinentLayout — places N continent ellipses inside a pixel-space
# bounding rectangle according to a shape. Pure geometry, no noise:
# returns ellipse descriptors that HexMapGen turns into altitude domes.
#
# Each ellipse: { center, a, b, angle, f1, f2 } in pixel space.
# `a` is the semi-major axis, `b` the semi-minor; foci sit on the major
# axis at `± c = sqrt(a² - b²)` from the center, rotated by `angle`.
class_name ContinentLayout

enum { SHAPE_GUANABARA, SHAPE_NORONHA, SHAPE_PEABIRU }

# Place `n` continents inside `rect` (pixel-space bounding box) using
# `shape`. `rng` drives axes, orientation and any seeded jitter.
static func place(shape: int, n: int, rng: RandomNumberGenerator, rect: Rect2) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if n <= 0:
		return result

	var center: Vector2 = rect.get_center()
	var half: Vector2 = rect.size * 0.5
	var ring_radius: float = minf(half.x, half.y) * 0.55
	# Per-continent size — fits comfortably inside its "slice" of the ring.
	var slot_radius: float = minf(half.x, half.y) * 0.30

	match shape:
		SHAPE_GUANABARA:
			# Continente-mãe no centro, n-1 satélites num anel.
			# n=1 → só o central; n=2 → central + 1 satélite.
			result.append(_make_ellipse(rng, center, slot_radius * 1.4, 0.25))
			var satellites: int = maxi(n - 1, 0)
			if satellites > 0:
				_place_on_ring(result, rng, center, ring_radius, satellites, slot_radius * 0.7)
		SHAPE_NORONHA:
			# n equispaçados num anel, sem central. Anel mais largo
			# pra deixar um "mar interno" claro.
			_place_on_ring(result, rng, center, ring_radius * 1.05, n, slot_radius * 0.85)
		SHAPE_PEABIRU:
			# n alinhados numa elipse muito alongada, rotação seeded.
			_place_on_line(result, rng, center, half, n, slot_radius * 0.8)
		_:
			_place_on_ring(result, rng, center, ring_radius, n, slot_radius)

	return result

static func _place_on_ring(out: Array[Dictionary], rng: RandomNumberGenerator, center: Vector2, radius: float, count: int, slot_a: float) -> void:
	if count <= 0:
		return
	var rot: float = rng.randf() * TAU
	for i: int in count:
		var theta: float = rot + TAU * float(i) / float(count)
		var c: Vector2 = center + Vector2(cos(theta), sin(theta)) * radius
		out.append(_make_ellipse(rng, c, slot_a, 0.35))

static func _place_on_line(out: Array[Dictionary], rng: RandomNumberGenerator, center: Vector2, half: Vector2, count: int, slot_a: float) -> void:
	if count <= 0:
		return
	var rot: float = rng.randf() * TAU
	var line_dir: Vector2 = Vector2(cos(rot), sin(rot))
	# Length: spans most of the smaller axis to stay inside the rect at any angle.
	var span: float = minf(half.x, half.y) * 1.6
	for i: int in count:
		var t: float = -0.5 + float(i) / float(maxi(count - 1, 1))
		var c: Vector2 = center + line_dir * (t * span)
		var ellipse: Dictionary = _make_ellipse(rng, c, slot_a, 0.45)
		# Align elongation along the chain direction for the trademark "fita".
		ellipse["angle"] = rot
		ellipse = _rebuild_foci(ellipse)
		out.append(ellipse)

static func _make_ellipse(rng: RandomNumberGenerator, c: Vector2, base_a: float, ecc_max: float) -> Dictionary:
	var a: float = base_a * rng.randf_range(0.85, 1.15)
	var e: float = rng.randf_range(0.0, ecc_max)            # eccentricity
	var b: float = a * sqrt(maxf(1.0 - e * e, 0.01))
	var angle: float = rng.randf() * TAU
	return _rebuild_foci({
		"center": c,
		"a": a,
		"b": b,
		"angle": angle,
		"f1": Vector2.ZERO,
		"f2": Vector2.ZERO,
	})

static func _rebuild_foci(ellipse: Dictionary) -> Dictionary:
	var a: float = float(ellipse["a"])
	var b: float = float(ellipse["b"])
	var angle: float = float(ellipse["angle"])
	var c_focal: float = sqrt(maxf(a * a - b * b, 0.0))
	var dir: Vector2 = Vector2(cos(angle), sin(angle))
	var center: Vector2 = ellipse["center"]
	ellipse["f1"] = center + dir * c_focal
	ellipse["f2"] = center - dir * c_focal
	return ellipse
