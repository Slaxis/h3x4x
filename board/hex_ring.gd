# HexRing — the rim of a hex in pixel art (J259): the pixels of a hex, as a board draws its top,
# that lie `width` steps or fewer from outside it, each one lit or clear, never blended, so an
# outline over the board, a hover, a selection or a border, is as crisp as the art under it. Its
# image is the box of the hex, white on clear, that a drawer paints in a colour, its corner on a
# whole pixel. `sides` says which of the six sides it follows, bit `d` the side that faces
# `Hex.direction(d)`, and `inset` how many steps in from them it begins. From afar, at a half or
# a third of the zoom, it is drawn two or three times wider, so it stays a pixel of the screen. A
# drawer keeps one for its layout, its textures made once and freed with it. Generic H3X4X.
class_name HexRing
extends RefCounted

## Every side.
const ALL: int = 63

const _ACROSS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var layout: HexLayout = null
var _textures: Dictionary = {}   # "width|sides|inset" -> its texture

func _init(p_layout: HexLayout = null) -> void:
	layout = p_layout

## Draws on `canvas` the rim of the hex at `coord`, its top `lift` pixels up the screen, `width`
## pixels of the board wide, and as many of the screen from afar, in `color`.
func draw(canvas: CanvasItem, coord: Vector2i, lift: float, width: int, color: Color, sides: int = ALL, inset: int = 0) -> void:
	if layout == null or width <= 0 or (sides & ALL) == 0:
		return
	var wide: int = width * steps_of(canvas)
	var key: String = "%d|%d|%d" % [wide, sides, inset]
	if not _textures.has(key):
		_textures[key] = ImageTexture.create_from_image(image(layout, wide, sides, inset))
	var at: Vector2 = layout.hex_to_pixel(coord) + Vector2(box(layout).position) - Vector2(0.0, lift)
	canvas.draw_texture(_textures[key] as Texture2D, at.round(), color)

## How many pixels of the board make one of the canvas `canvas` is drawn on: 1 up close, and 2,
## 3… from afar, at a half, a third… of the zoom.
static func steps_of(canvas: CanvasItem) -> int:
	var zoom: float = absf(canvas.get_global_transform_with_canvas().get_scale().x)
	return 1 if zoom >= 1.0 or zoom <= 0.0 else maxi(1, roundi(1.0 / zoom))

## The box of a hex from its centre, on whole pixels: where its image goes.
static func box(p_layout: HexLayout) -> Rect2i:
	var origin: Vector2 = p_layout.hex_to_pixel(Vector2i.ZERO)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for corner: Vector2 in p_layout.corners(Vector2i.ZERO):
		lo = lo.min(corner - origin)
		hi = hi.max(corner - origin)
	var start := Vector2i(lo.round())
	return Rect2i(start, Vector2i(hi.round()) - start)

## The rim of a hex as an image of its box: white where a pixel's middle lies inside the hex, as
## the board draws its top, more than `inset` and at most `inset + width` steps, across or along,
## from a pixel outside it, and nearest a side in `sides`; clear elsewhere.
static func image(p_layout: HexLayout, width: int, sides: int = ALL, inset: int = 0) -> Image:
	var area: Rect2i = box(p_layout)
	var w: int = area.size.x
	var h: int = area.size.y
	var origin: Vector2 = p_layout.hex_to_pixel(Vector2i.ZERO)
	var corners := PackedVector2Array()
	for corner: Vector2 in p_layout.corners(Vector2i.ZERO):
		corners.append(corner - origin)
	var depth: PackedInt32Array = _depths(area, corners, inset + width)
	var edges: Array = _sides_of(p_layout, corners)
	var out: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y: int in h:
		for x: int in w:
			var d: int = depth[y * w + x]
			if d <= inset or d > inset + width:
				continue
			if (sides & ALL) == ALL or (_nearest(Vector2(area.position) + Vector2(x + 0.5, y + 0.5), edges) & sides) != 0:
				out.set_pixel(x, y, Color.WHITE)
	return out

# How many steps, across or along, each pixel of the box is from one outside the hex, up to
# `deepest`: 0 outside, and -1 deeper than that.
static func _depths(area: Rect2i, corners: PackedVector2Array, deepest: int) -> PackedInt32Array:
	var w: int = area.size.x
	var h: int = area.size.y
	var depth := PackedInt32Array()
	depth.resize(w * h)
	for y: int in h:
		for x: int in w:
			var middle: Vector2 = Vector2(area.position) + Vector2(x + 0.5, y + 0.5)
			depth[y * w + x] = -1 if Geometry2D.is_point_in_polygon(middle, corners) else 0
	var queue := PackedInt32Array()
	for y: int in h:
		for x: int in w:
			if depth[y * w + x] == -1 and _by_outside(depth, w, h, x, y):
				depth[y * w + x] = 1
				queue.append(y * w + x)
	var head: int = 0
	while head < queue.size():
		var i: int = queue[head]
		head += 1
		if depth[i] >= deepest:
			continue
		var row: int = floori(float(i) / float(w))
		for step: Vector2i in _ACROSS:
			var x: int = i - row * w + step.x
			var y: int = row + step.y
			if x >= 0 and y >= 0 and x < w and y < h and depth[y * w + x] == -1:
				depth[y * w + x] = depth[i] + 1
				queue.append(y * w + x)
	return depth

# Whether a pixel of the box has a pixel outside the hex next to it, across or along, the edge of
# the box too.
static func _by_outside(depth: PackedInt32Array, w: int, h: int, x: int, y: int) -> bool:
	for step: Vector2i in _ACROSS:
		var nx: int = x + step.x
		var ny: int = y + step.y
		if nx < 0 or ny < 0 or nx >= w or ny >= h or depth[ny * w + nx] == 0:
			return true
	return false

# The sides of a hex, each [a, b, bit]: its two corners, and the bit of the direction it faces.
static func _sides_of(p_layout: HexLayout, corners: PackedVector2Array) -> Array:
	var origin: Vector2 = p_layout.hex_to_pixel(Vector2i.ZERO)
	var out: Array = []
	for s: int in corners.size():
		var a: Vector2 = corners[s]
		var b: Vector2 = corners[(s + 1) % corners.size()]
		var bit: int = 0
		var best: float = INF
		for d: int in 6:
			var half: Vector2 = (p_layout.hex_to_pixel(Hex.direction(d)) - origin) * 0.5
			if half.distance_to((a + b) * 0.5) < best:
				best = half.distance_to((a + b) * 0.5)
				bit = 1 << d
		out.append([a, b, bit])
	return out

# The bits of the sides nearest a point, two where it is as near to both.
static func _nearest(point: Vector2, edges: Array) -> int:
	var near: float = INF
	var bits: int = 0
	for edge: Array in edges:
		var gap: float = point.distance_to(Geometry2D.get_closest_point_to_segment(point, edge[0], edge[1]))
		if gap < near - 0.001:
			near = gap
			bits = int(edge[2])
		elif gap <= near + 0.001:
			bits |= int(edge[2])
	return bits
