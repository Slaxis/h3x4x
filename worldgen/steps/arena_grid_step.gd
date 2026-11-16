# ArenaGridStep — the relief of an arena from a 3x3 grid, "tipo tic tac toe"
# (J155): each block draws a landform and a shape, an island, a ridge or a fill,
# and the grid is bent, as a whole and block by block, before the shapes are laid
# on it, "esse warp mais caotico possivel". The blocks on the axis of the split are
# the lanes, drawn free; every other block shares its landform and its shape with
# its mirror across the split, so both sides get the same kind of ground.
#
# The warp maps each hex to the grid: a noise bends the borders, the four corners
# of a geometry (a square, a rectangle, a rhombus, a parallelogram, a trapezoid)
# turn and stretch the whole, and a jitter of the 16 nodes makes each block its
# own quadrilateral. A draw that cuts too much of the grid off the map is drawn
# again, never shrunk.
#
# It makes the ArenaField of the attempt, `ctx["field"]`, with the relief in
# levels; ArenaLevelsStep turns it into the map's z.
class_name ArenaGridStep
extends WorldgenStep

const PARAMS: Dictionary = {
	"margin":        { "type": "float",  "default": 0.07 },
	"eps":           { "type": "float",  "default": 0.06 },
	"split":         { "type": "string", "default": "diagonal" },
	"layout":        { "type": "array",  "default": [["P", "S", "S"], ["S", "P", "S"], ["S", "S", "P"]] },
	"levels":        { "type": "dict",   "default": { "P": { "flat": 1 }, "S": { "hills": 1 } } },
	"shapes":        { "type": "dict",   "default": { "circle_in": 1 } },
	"shapes_by_key": { "type": "dict",   "default": {} },
	"angle_by_key":  { "type": "dict",   "default": {} },
	"weight_by_key": { "type": "dict",   "default": {} },
	"align":         { "type": "array",  "default": [] },
	"geometries":    { "type": "dict",   "default": { "square": { "weight": 1 } } },
	"warp":          { "type": "dict",   "default": {} },
	"rough":         { "type": "float",  "default": 0.5 },
	"rough_freq":    { "type": "float",  "default": 0.11 },
	"ridged":        { "type": "bool",   "default": false },
	"ground":        { "type": "string", "default": "flat" },
	"ground_level":  { "type": "float",  "default": NAN },
	"outside":       { "type": "string", "default": "ground" },
	"border":        { "type": "dict",   "default": {} },
	"mirror_noise":  { "type": "bool",   "default": false },
}
const WARP: Dictionary = {
	"jitter": 0.28, "noise": 2.2, "noise_freq": 0.05, "max_cut": 1.2, "max_cut_block": 0.6, "tries": 30,
}

func apply(hexmap: HexMap, ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var field := ArenaField.new()
	field.build(hexmap)
	ctx["field"] = field
	var margin: float = float(_param(ctx, "margin"))
	field.cell = (1.0 - 2.0 * margin) * minf(field.across, float(hexmap.height - 1)) / 3.0
	var split: String = String(_param(ctx, "split"))
	_warp(field, ctx, rng)
	field.blocks = _blocks(ctx, rng, split)
	for b: int in 9:
		if _mirror_block(split, b % 3, b / 3) == Vector2i(b % 3, b / 3):
			field.lanes.append(b)
	for i: int in field.n:
		var q: Vector2 = field.g[i]
		if q.x >= 0.0 and q.x < 3.0 and q.y >= 0.0 and q.y < 3.0:
			field.block[i] = int(q.y) * 3 + int(q.x)
	_noise_places(field, ctx, split)
	_relief(field, ctx, rng)

# --- the warp ---------------------------------------------------------------------

func _warp(field: ArenaField, ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var wp: Dictionary = WARP.duplicate()
	wp.merge(_param(ctx, "warp") as Dictionary, true)
	var geometries: Dictionary = _param(ctx, "geometries")
	var weights: Dictionary = {}
	for id: String in geometries:
		weights[id] = float((geometries[id] as Dictionary).get("weight", 0.0))
	var geo_id: String = String(_pick(rng, weights))
	var geo: Dictionary = geometries.get(geo_id, {})
	var nx := FastNoiseLite.new()
	nx.seed = rng.randi()
	nx.frequency = float(wp["noise_freq"])
	nx.fractal_octaves = 2
	var ny := FastNoiseLite.new()
	ny.seed = rng.randi()
	ny.frequency = float(wp["noise_freq"])
	ny.fractal_octaves = 2
	var amp: float = float(wp["noise"])
	var jit: float = float(wp["jitter"])
	var tries: int = 0
	while true:
		tries += 1
		var corners: Array[Vector2] = _corners(rng, geo)
		var jitter: Array[Vector2] = []
		for _k: int in 16:
			jitter.append(Vector2(rng.randf_range(-jit, jit), rng.randf_range(-jit, jit)))
		var count := PackedInt32Array()
		count.resize(9)
		for i: int in field.n:
			var p: Vector2 = field.pos[i]
			p += Vector2(nx.get_noise_2dv(field.pos[i]), ny.get_noise_2dv(field.pos[i])) * amp
			var q: Vector2 = _unbilinear(corners, (p - field.centre) / field.cell) * 3.0
			q += _lattice(jitter, q)
			field.g[i] = q
			if q.x >= 0.0 and q.x < 3.0 and q.y >= 0.0 and q.y < 3.0:
				count[int(q.y) * 3 + int(q.x)] += 1
		var cut: float = 0.0
		var worst: float = 0.0
		for b: int in 9:
			var area: float = _block_area(corners, b % 3, b / 3) * field.cell * field.cell / ArenaField.COLUMN_STEP
			var lost: float = clampf(1.0 - float(count[b]) / maxf(area, 0.001), 0.0, 1.0)
			cut += lost
			worst = maxf(worst, lost)
		if (cut <= float(wp["max_cut"]) and worst <= float(wp["max_cut_block"])) or tries >= int(wp["tries"]):
			field.geometry = geo_id
			field.warp_tries = tries
			field.warp_cut = cut
			return

# The four corners of the grid, in blocks around the centre, (u, v) = (0, 0), (1, 0),
# (0, 1), (1, 1), as the geometry turns, stretches, shears or narrows them.
func _corners(rng: RandomNumberGenerator, geo: Dictionary) -> Array[Vector2]:
	var h: float = 1.5
	var c: Array[Vector2] = [Vector2(-h, -h), Vector2(h, -h), Vector2(-h, h), Vector2(h, h)]
	if geo.has("stretch"):
		var s: float = _range(rng, geo["stretch"])
		var axis: float = deg_to_rad(float(_choice(rng, geo["axes"])))
		var rot := Transform2D(axis, Vector2.ZERO)
		var m: Transform2D = rot * Transform2D(Vector2(s, 0.0), Vector2(0.0, 1.0 / s), Vector2.ZERO) * rot.affine_inverse()
		if bool(geo.get("level", false)):
			m = Transform2D(-axis, Vector2.ZERO) * m
		for k: int in 4:
			c[k] = m * c[k]
	if geo.has("shear"):
		var sh: float = _range(rng, geo["shear"]) * (1.0 if rng.randf() < 0.5 else -1.0)
		var along: int = int(_choice(rng, geo["axes"]))
		for k: int in 4:
			if along == 0:
				c[k].x += sh * c[k].y
			else:
				c[k].y += sh * c[k].x
	if geo.has("ratio"):
		var r: float = _range(rng, geo["ratio"])
		var short: float = 2.0 * r / (1.0 + r)
		var long: float = 2.0 / (1.0 + r)
		var rot := Transform2D(deg_to_rad(float(_choice(rng, geo["sides"]))), Vector2.ZERO)
		for k: int in 4:
			var f: Vector2 = rot.affine_inverse() * c[k]
			f.y *= short if f.x > 0.0 else long
			c[k] = rot * f
	var scale: float = float(geo.get("scale", 1.0))
	var turn := Transform2D(deg_to_rad(_range(rng, geo.get("turn", [0.0, 0.0]))), Vector2.ZERO)
	for k: int in 4:
		c[k] = turn * (c[k] * scale)
	return c

static func _bilinear(c: Array[Vector2], u: float, v: float) -> Vector2:
	return c[0].lerp(c[1], u).lerp(c[2].lerp(c[3], u), v)

# The grid position of a point, by Newton on the bilinear map of the corners.
static func _unbilinear(c: Array[Vector2], p: Vector2) -> Vector2:
	var u: float = 0.5
	var v: float = 0.5
	for _it: int in 8:
		var top: Vector2 = c[0].lerp(c[1], u)
		var bottom: Vector2 = c[2].lerp(c[3], u)
		var r: Vector2 = top.lerp(bottom, v) - p
		var du_vec: Vector2 = (c[1] - c[0]) * (1.0 - v) + (c[3] - c[2]) * v
		var dv_vec: Vector2 = bottom - top
		var det: float = du_vec.x * dv_vec.y - du_vec.y * dv_vec.x
		if absf(det) < 1e-9:
			break
		var du: float = (r.x * dv_vec.y - r.y * dv_vec.x) / det
		var dv: float = (du_vec.x * r.y - du_vec.y * r.x) / det
		u = clampf(u - du, -1.5, 2.5)
		v = clampf(v - dv, -1.5, 2.5)
		if absf(du) + absf(dv) < 1e-5:
			break
	return Vector2(u, v)

static func _block_area(c: Array[Vector2], i: int, j: int) -> float:
	var a: Vector2 = _bilinear(c, i / 3.0, j / 3.0)
	var b: Vector2 = _bilinear(c, (i + 1) / 3.0, j / 3.0)
	var d: Vector2 = _bilinear(c, (i + 1) / 3.0, (j + 1) / 3.0)
	var e: Vector2 = _bilinear(c, i / 3.0, (j + 1) / 3.0)
	return 0.5 * absf(a.cross(b) + b.cross(d) + d.cross(e) + e.cross(a))

static func _lattice(jitter: Array[Vector2], q: Vector2) -> Vector2:
	var x: float = clampf(q.x, 0.0, 2.999)
	var y: float = clampf(q.y, 0.0, 2.999)
	var i: int = int(x)
	var j: int = int(y)
	var u: float = x - i
	var v: float = y - j
	var a: Vector2 = jitter[j * 4 + i].lerp(jitter[j * 4 + i + 1], u)
	var b: Vector2 = jitter[(j + 1) * 4 + i].lerp(jitter[(j + 1) * 4 + i + 1], u)
	return a.lerp(b, v)

# --- the blocks, mirrored on the split -----------------------------------------------

# Each block draws its landform from the table of its key in the layout; a block and
# its mirror on the split share landform and shape, and the blocks on the axis are
# drawn free.
func _blocks(ctx: Dictionary, rng: RandomNumberGenerator, split: String) -> Array:
	var layout: Array = _param(ctx, "layout")
	var levels: Dictionary = _param(ctx, "levels")
	var out: Array = []
	out.resize(9)
	for j: int in 3:
		for i: int in 3:
			if out[j * 3 + i] != null:
				continue
			var key: String = String((layout[j] as Array)[i])
			var landform: String = String(_pick(rng, levels.get(key, { "flat": 1 })))
			var z: int = maxi(ArenaField.LANDFORMS.find(landform), 0)
			var bl: Dictionary = _block(ctx, rng, key, i, j, z)
			out[j * 3 + i] = bl
			var t: Vector2i = _mirror_block(split, i, j)
			if t != Vector2i(i, j):
				out[t.y * 3 + t.x] = _twin(split, bl)
	return out

func _block(ctx: Dictionary, rng: RandomNumberGenerator, key: String, i: int, j: int, landform: int) -> Dictionary:
	var shapes: Dictionary = _param(ctx, "shapes")
	var by_key: Dictionary = _param(ctx, "shapes_by_key")
	if by_key.has(key):
		shapes = by_key[key]
	var shape: String = String(_pick(rng, shapes))
	var align: Array = []
	var angle_by_key: Dictionary = _param(ctx, "angle_by_key")
	if angle_by_key.has(key):
		align = angle_by_key[key]
	else:
		align = _param(ctx, "align")
	var c := Vector2(i + 0.5 + rng.randf_range(-0.12, 0.12), j + 0.5 + rng.randf_range(-0.12, 0.12))
	var flip: float = 1.0 if rng.randf() < 0.5 else -1.0
	var parts: Array = []
	match shape:
		"circle_in":
			var r: float = rng.randf_range(0.36, 0.48)
			parts.append(_part(c, r, r, 0.0))
		"circle_out":
			var r: float = rng.randf_range(0.58, 0.72)
			parts.append(_part(c, r, r, 0.0))
		"ellipse_h", "ellipse_v":
			var ang: float = deg_to_rad(rng.randf_range(-10.0, 10.0)) + (PI * 0.5 if shape == "ellipse_v" else 0.0)
			parts.append(_part(c, rng.randf_range(0.7, 0.95), rng.randf_range(0.32, 0.45), ang))
		"ridge":
			parts.append(_part(c, rng.randf_range(0.95, 1.25), rng.randf_range(0.2, 0.3), _aligned(rng, align, 25.0, 65.0, flip)))
		"ellipse_diag":
			parts.append(_part(c, rng.randf_range(0.75, 1.0), rng.randf_range(0.3, 0.42), _aligned(rng, align, 25.0, 50.0, flip)))
		"islet":
			var ang: float = _aligned(rng, align, 25.0, 65.0, flip)
			var across_dir := Vector2(-sin(ang), cos(ang))
			var along := Vector2(cos(ang), sin(ang))
			for off: float in [-0.3, 0.0, 0.3]:
				var cc: Vector2 = c + across_dir * (off + rng.randf_range(-0.05, 0.05)) + along * rng.randf_range(-0.15, 0.15)
				parts.append(_part(cc, rng.randf_range(0.45, 0.75), rng.randf_range(0.1, 0.17), ang + deg_to_rad(rng.randf_range(-6.0, 6.0))))
		"fill":
			var p: Dictionary = _part(Vector2(i + 0.5, j + 0.5), 0.75, 0.75, 0.0)
			p["kernel"] = "square"
			parts.append(p)
	return { "key": key, "level": landform, "shape": shape, "parts": parts }

static func _aligned(rng: RandomNumberGenerator, align: Array, lo: float, hi: float, flip: float) -> float:
	if align.size() == 2:
		return deg_to_rad(rng.randf_range(float(align[0]), float(align[1])))
	return deg_to_rad(rng.randf_range(lo, hi)) * flip

static func _part(c: Vector2, a: float, b: float, angle: float) -> Dictionary:
	return { "c": c, "a": a, "b": b, "angle": angle, "kernel": "round" }

static func _mirror_block(split: String, i: int, j: int) -> Vector2i:
	match split:
		"diagonal":
			return Vector2i(j, i)
		"antidiagonal":
			return Vector2i(2 - j, 2 - i)
		"vertical":
			return Vector2i(2 - i, j)
		"horizontal":
			return Vector2i(i, 2 - j)
	return Vector2i(i, j)

static func mirror_point(split: String, c: Vector2) -> Vector2:
	match split:
		"diagonal":
			return Vector2(c.y, c.x)
		"antidiagonal":
			return Vector2(3.0 - c.y, 3.0 - c.x)
		"vertical":
			return Vector2(3.0 - c.x, c.y)
		"horizontal":
			return Vector2(c.x, 3.0 - c.y)
	return c

static func _mirror_angle(split: String, a: float) -> float:
	match split:
		"diagonal", "antidiagonal":
			return PI * 0.5 - a
		"vertical":
			return PI - a
		"horizontal":
			return -a
	return a

static func _twin(split: String, bl: Dictionary) -> Dictionary:
	var twin: Dictionary = bl.duplicate()
	var parts: Array = []
	for p: Dictionary in bl["parts"]:
		var q: Dictionary = p.duplicate()
		q["c"] = mirror_point(split, p["c"])
		q["angle"] = _mirror_angle(split, float(p["angle"]))
		parts.append(q)
	twin["parts"] = parts
	return twin

# The side of a grid position before the band: 1 for side A, 2 for side B.
static func raw_side(split: String, q: Vector2) -> int:
	var a: bool = false
	match split:
		"diagonal":
			a = q.y > q.x
		"antidiagonal":
			a = q.x + q.y > 3.0
		"vertical":
			a = q.x < 1.5
		_:
			a = q.y > 1.5
	return 1 if a else 2

# With `mirror_noise`, the noises of the land are read in grid space, and side B
# reads them through the mirror of the split: both sides get the same pattern, bent
# each its own way by the warp.
func _noise_places(field: ArenaField, ctx: Dictionary, split: String) -> void:
	if not bool(_param(ctx, "mirror_noise")):
		return
	for i: int in field.n:
		var q: Vector2 = field.g[i]
		if raw_side(split, q) == 2:
			q = mirror_point(split, q)
		field.npos[i] = q * field.cell

# --- the relief ------------------------------------------------------------------------

# Each hex mixes the levels of the shapes over it, by a kernel that fades to their
# rims, over the ground of the arena, plus a noise that roughens the high ground
# more; a soft border pulls the ring toward its landform.
func _relief(field: ArenaField, ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var rough := FastNoiseLite.new()
	rough.seed = rng.randi()
	rough.frequency = float(_param(ctx, "rough_freq"))
	rough.fractal_octaves = 3
	if bool(_param(ctx, "ridged")):
		rough.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var ground: float = float(_param(ctx, "ground_level"))
	if is_nan(ground):
		ground = ArenaField.target_of(String(_param(ctx, "ground")))
	if is_nan(ground):
		ground = 0.5
	var eps: float = float(_param(ctx, "eps"))
	var amount: float = float(_param(ctx, "rough"))
	var clamp_outside: bool = String(_param(ctx, "outside")) == "clamp"
	var border: Dictionary = _param(ctx, "border")
	var ring: float = NAN
	var width: float = float(border.get("width", 0.0))
	if border.has("landform") and not bool(border.get("sharp", false)):
		ring = ArenaField.target_of(String(border["landform"]))
	var weights: Dictionary = _param(ctx, "weight_by_key")
	var parts: Array = []
	for bl: Dictionary in field.blocks:
		for p: Dictionary in bl["parts"]:
			parts.append([p["c"], float(p["a"]), float(p["b"]), float(p["angle"]), String(p["kernel"]) == "square",
				ArenaField.TARGET[int(bl["level"])], float(weights.get(bl["key"], 1.0))])
	for i: int in field.n:
		var q: Vector2 = field.g[i]
		if clamp_outside:
			q = q.clamp(Vector2.ZERO, Vector2(3.0, 3.0))
		var sum: float = eps * ground
		var weight: float = eps
		for p: Array in parts:
			var d: Vector2 = q - (p[0] as Vector2)
			var ang: float = p[3]
			var u: float = (d.x * cos(ang) + d.y * sin(ang)) / float(p[1])
			var v: float = (-d.x * sin(ang) + d.y * cos(ang)) / float(p[2])
			var rho2: float = sqrt(u * u * u * u + v * v * v * v) if bool(p[4]) else u * u + v * v
			if rho2 < 1.0:
				var k: float = (1.0 - rho2) * (1.0 - rho2) * float(p[6])
				sum += k * float(p[5])
				weight += k
		var value: float = sum / weight
		value += rough.get_noise_2dv(field.npos[i]) * amount * (1.0 + 0.5 * clampf(value, 0.0, 3.0))
		if not is_nan(ring):
			value = lerpf(value, ring, 1.0 - smoothstep(0.0, width, field.edge[i]))
		field.level[i] = value

# --- the dice ----------------------------------------------------------------------------

static func _pick(rng: RandomNumberGenerator, weights: Dictionary) -> Variant:
	var total: float = 0.0
	for k: Variant in weights:
		total += maxf(float(weights[k]), 0.0)
	var roll: float = rng.randf() * total
	for k: Variant in weights:
		var w: float = maxf(float(weights[k]), 0.0)
		if w <= 0.0:
			continue
		roll -= w
		if roll <= 0.0:
			return k
	for k: Variant in weights:
		if float(weights[k]) > 0.0:
			return k
	return weights.keys()[0] if not weights.is_empty() else ""

static func _range(rng: RandomNumberGenerator, r: Array) -> float:
	return rng.randf_range(float(r[0]), float(r[1]))

static func _choice(rng: RandomNumberGenerator, list: Array) -> Variant:
	return list[rng.randi_range(0, list.size() - 1)]
