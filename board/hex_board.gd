# HexBoard — draws a board of hex tiles: flat colours seen from above, or columns
# that rise from the floor of the board to their tops (J170). Generic H3X4X.
#
# Flat: feed `set_tiles` a coordinate -> Color map. No tile outlines: tiles are
# filled and slightly inflated so that neighbours sharing a colour merge into a
# single uniform region, and the grid only shows where the colour changes.
#
# Columns: `add_image` puts an image in the atlas of the board and gives its id, and
# `set_columns` takes a HexColumn per hex; a column's `top_tile` lays an image on its top, cut to
# the hex, in place of its colour. A level of height lifts a hex by `level`
# pixels up the screen and nothing else moves, so the walls the camera sees are the
# ones that face the bottom of the screen, each with its `light`, left to right. The
# whole board is one list of triangles over one texture, built once and drawn in a
# single call, back to front: first what lies under the liquids, then the liquids as
# one translucent sheet, then all that stands above them. `set_tiles` then tints the
# top of each column by `tint` without building it again, as `set_overlay` changes
# the images a column keeps a place for; `pick` finds the column under a point, the
# front ones first, and `top_of` says where a column's top is. `set_veils` lays a colour,
# with its alpha, over the top and the walls seen of each column named, to darken or hide
# them, in the same way, and knows no rule of any game.
#
# What stands on a top, a column's `decor`, as trees and rocks, is drawn in the same list,
# each image with its foot on the top, right after its column and back to front by its feet:
# so a tree covers what lies behind it, the columns in front of it cover its foot, and one
# draw call paints a forest of the same few images, as a MultiMesh would, with the relief
# and the veils in the right order (J296). A veil that hides a column whole hides what
# stands on it; a lighter one darkens it as much as it darkens the top.
#
# Pixel art keeps its pixels square and whole: `pixel_times` says how many times an image is
# drawn, a whole number, for whoever stands images on a board (J263). The board reads its atlas
# nearest, crisp up close and smooth from afar by its mipmaps; each decoration stands on whole
# pixels; and a floor, `add_floor`, is laid on the tops at its own size, repeated and aligned to
# the pixels of the board, so the hexes of one ground join with no seam (J258).
class_name HexBoard
extends Node2D

const ATLAS_WIDTH: int = 2048
const GUTTER: int = 8          # clear pixels around each image of the atlas, so its mipmaps stay apart
const WHITE: int = 8           # the white square of the atlas, which the plain triangles read
const NONE: float = -1.0e9
const HIDES: float = 0.99      # the alpha from which a veil hides a column whole, and what stands on it

var layout: HexLayout = HexLayout.new()
var seam: float = 1.0   # outward inflation (px) so same-color tiles fuse

var level: float = 8.0                     # the pixels a level of height lifts a top
var floor_level: float = -4.0              # the bottom of the columns at the edge of the board, in levels
var light: PackedFloat32Array = PackedFloat32Array([0.86, 0.70, 0.56])   # the walls seen, left to right
var seam_shade: float = 0.78               # the line between two levels of a wall, against its band
var seam_width: float = 1.0                # its width, in pixels: a whole one, for pixel art
var lift_light: float = 0.0                # how much brighter a top draws for each level above 0
var tint: float = 0.0                      # how much the colours of `set_tiles` cover the tops of the columns

var _tiles: Dictionary = {}  # Vector2i -> Color
var _columns: Array[HexColumn] = []
var _at: Dictionary = {}                   # Vector2i -> its index in _columns
var _images: Array[Image] = []
var _regions: Array[Rect2] = []            # the place of each image in the atlas, in UV, then of each floor's phases
var _floors: Dictionary = {}               # a floor's image id -> { phase: Vector2i -> its index in _regions }
var _atlas: ImageTexture = null
var _white: Vector2 = Vector2.ZERO         # the UV of the middle of the white square
var _corners: PackedVector2Array = PackedVector2Array()   # the corners of a hex, from its centre
var _box: Rect2 = Rect2()                  # the box of a hex, from its centre: where its images go
var _faces: Array[Dictionary] = []         # the walls seen: { dir, a, b, light }
var _behind := PackedInt32Array()          # the neighbour each wall seen of each column faces, -1 none
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()
var _veils: Dictionary = {}  # Vector2i -> Color
var _veil_at := PackedInt32Array()         # the first point of each column's veil: its top, then its walls seen
var _tint_at := PackedInt32Array()         # the first point of each column's tint
var _overlay_at := PackedInt32Array()      # the first point of each column's overlays
var _decor_at := PackedInt32Array()        # the first point of each column's decorations
var _bright := PackedFloat32Array()        # the light of each column's top
var _lows := PackedFloat32Array()          # each wall seen of each column: the level it goes down to
var _low_level: float = 0.0
var _high_level: float = 0.0

func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS

func set_tiles(tiles: Dictionary) -> void:
	_tiles = tiles
	if not _columns.is_empty():
		_apply_tints()
	queue_redraw()

## Veils the columns: a coordinate -> Color map, the colour laid over the top and the walls
## seen of that column, its alpha how much it hides. A column not named is clear.
func set_veils(veils: Dictionary) -> void:
	_veils = veils
	if not _columns.is_empty():
		_apply_veils()
	queue_redraw()

func tile_count() -> int:
	return _tiles.size()

# --- Columns ---

# Puts an image in the atlas of the board, for the columns to draw by its id.
func add_image(image: Image) -> int:
	_images.append(_rgba8(image))
	_atlas = null
	return _images.size() - 1

## Puts an image of the ground in the atlas, to be laid on the tops at its own size, repeated and
## aligned to the pixels of the board, so the hexes of one ground join with no seam and each of
## its pixels is a pixel of the board (J258); its id, which a column's `top_tile`, `sheet` and
## `tiles` take as any other image's.
func add_floor(image: Image) -> int:
	var id: int = add_image(image)
	_floors[id] = {}
	return id

func image_count() -> int:
	return _images.size()

# The atlas of the board, every image added in one texture with its mipmaps; null
# before the first columns.
func atlas() -> Texture2D:
	return _atlas

func has_columns() -> bool:
	return not _columns.is_empty()

func column_of(coord: Vector2i) -> HexColumn:
	var i: int = int(_at.get(coord, -1))
	return _columns[i] if i >= 0 else null

func set_columns(columns: Array[HexColumn]) -> void:
	_columns = columns
	_at.clear()
	for i: int in columns.size():
		_at[columns[i].coord] = i
	_read_shape()
	if _atlas == null or _floors_missing():
		_bake()
	_build()
	_apply_tints()
	_apply_veils()
	queue_redraw()

# Puts an image, by its id, in one of the places a column keeps over its images,
# with its alpha, or empties it with -1; the board shows it at its next frame. An
# image added after the columns were set shows once they are set again.
func set_overlay(coord: Vector2i, place: int, tile: int, alpha: float = 1.0) -> void:
	var i: int = int(_at.get(coord, -1))
	if i < 0 or place < 0 or place >= _columns[i].overlays or i >= _overlay_at.size():
		return
	var first: int = _overlay_at[i] + place * 4
	if tile < 0 or tile >= _regions.size() or alpha <= 0.0:
		for k: int in 4:
			_colors[first + k] = Color(0.0, 0.0, 0.0, 0.0)
			_uvs[first + k] = _white
	else:
		var region: Rect2 = _regions[tile]
		var color := Color(_bright[i], _bright[i], _bright[i], alpha)
		_uvs[first] = region.position
		_uvs[first + 1] = Vector2(region.end.x, region.position.y)
		_uvs[first + 2] = region.end
		_uvs[first + 3] = Vector2(region.position.x, region.end.y)
		for k: int in 4:
			_colors[first + k] = color
	queue_redraw()

# How many points the columns are drawn with, for whoever measures the board.
func point_count() -> int:
	return _points.size()

## The colour the decoration `k` of a column is drawn in now, back to front: its shade in the
## light of the top, under the column's veil; clear when the veil hides it or there is none.
func decor_color(coord: Vector2i, k: int) -> Color:
	var i: int = int(_at.get(coord, -1))
	if i < 0 or i >= _decor_at.size() or _decor_at[i] < 0 or k < 0 or k >= _columns[i].decor.size():
		return Color(0.0, 0.0, 0.0, 0.0)
	return _colors[_decor_at[i] + 4 * k]

## How many times an image `native` pixels tall is drawn to stand about `wanted` pixels tall in
## pixel art: the most whole times that fit in it, and once when not even one does, so each of
## its pixels stays a whole square of the board (J263).
static func pixel_times(wanted: float, native: float) -> int:
	return maxi(1, floori(wanted / maxf(native, 1.0) + 0.0001))

# The pixels a column's top stands above its hex on the ground plane.
func lift_of(coord: Vector2i) -> float:
	var i: int = int(_at.get(coord, -1))
	return _columns[i].surface * level if i >= 0 else 0.0

# Where the middle of a column's top is drawn.
func top_of(coord: Vector2i) -> Vector2:
	return layout.hex_to_pixel(coord) - Vector2(0.0, lift_of(coord))

# The hex whose column covers a point, testing the columns in front first: its top
# or one of its walls. Off the columns, the hex under the point on the ground.
func pick(point: Vector2) -> Vector2i:
	if _columns.is_empty():
		return layout.pixel_to_hex(point)
	var seen: Dictionary = {}
	var found: Array[Vector3] = []
	var steps: int = maxi(int(ceilf((_high_level - _low_level) * 4.0)), 1)
	for s: int in steps + 1:
		var at: float = lerpf(_low_level, _high_level, float(s) / float(steps))
		var base: Vector2i = layout.pixel_to_hex(point + Vector2(0.0, at * level))
		for k: int in 7:
			var coord: Vector2i = base if k == 6 else Hex.neighbor(base, k)
			if seen.has(coord):
				continue
			seen[coord] = true
			var i: int = int(_at.get(coord, -1))
			if i >= 0:
				var centre: Vector2 = layout.hex_to_pixel(coord)
				found.append(Vector3(centre.y, centre.x, float(i)))
	found.sort()
	for k: int in range(found.size() - 1, -1, -1):
		var i: int = int(found[k].z)
		if _covers(i, point):
			return _columns[i].coord
	return layout.pixel_to_hex(point)

func _covers(i: int, point: Vector2) -> bool:
	var column: HexColumn = _columns[i]
	var local: Vector2 = point - layout.hex_to_pixel(column.coord)
	var lift: float = column.surface * level
	if Geometry2D.is_point_in_polygon(local + Vector2(0.0, lift), _corners):
		return true
	for f: int in _faces.size():
		var low: float = _lows[i * _faces.size() + f]
		if low >= column.surface:
			continue
		var a: Vector2 = _faces[f]["a"]
		var b: Vector2 = _faces[f]["b"]
		var down := Vector2(0.0, low * level)
		var quad := PackedVector2Array([a - Vector2(0.0, lift), b - Vector2(0.0, lift), b - down, a - down])
		if Geometry2D.is_point_in_polygon(local, quad):
			return true
	return false

# Pixel-space bounding box of all tiles, padded: with columns, from the tallest top
# down to the floor of the walls.
func bounds() -> Rect2:
	if not _columns.is_empty():
		var box := Rect2()
		var first := true
		for i: int in _columns.size():
			var column: HexColumn = _columns[i]
			var centre: Vector2 = layout.hex_to_pixel(column.coord)
			var low: float = column.surface
			for f: int in _faces.size():
				low = minf(low, _lows[i * _faces.size() + f])
			var top := Rect2(centre + _box.position - Vector2(0.0, column.surface * level), _box.size)
			var both: Rect2 = top.expand(centre + _box.end - Vector2(0.0, low * level))
			box = both if first else box.merge(both)
			first = false
		return box.grow(layout.size.x * 0.5)
	if _tiles.is_empty():
		return Rect2()
	var rect := Rect2()
	var first := true
	for coord: Vector2i in _tiles:
		var c: Vector2 = layout.hex_to_pixel(coord)
		if first:
			rect = Rect2(c, Vector2.ZERO)
			first = false
		else:
			rect = rect.expand(c)
	return rect.grow(maxf(layout.size.x, layout.size.y))

func _draw() -> void:
	if not _columns.is_empty():
		if not _indices.is_empty() and _atlas != null:
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _indices, _points, _colors, _uvs,
				PackedInt32Array(), PackedFloat32Array(), _atlas.get_rid())
		return
	for coord: Vector2i in _tiles:
		draw_colored_polygon(layout.corners(coord, seam), _tiles[coord])

# --- The atlas ---

static func _rgba8(image: Image) -> Image:
	if image.get_format() == Image.FORMAT_RGBA8 and not image.has_mipmaps():
		return image
	var copy: Image = image.duplicate() as Image
	if copy.is_compressed():
		copy.decompress()
	copy.clear_mipmaps()
	copy.convert(Image.FORMAT_RGBA8)
	return copy

# Every image in one texture, in shelves, each with a clear gutter, and a white
# square first, then each floor in each phase the columns lay it in; its mipmaps made
# once, so a board seen from afar stays smooth.
func _bake() -> void:
	var all: Array[Image] = _images.duplicate()
	all.append_array(_floor_phases())
	var sizes: Array[Vector2i] = [Vector2i(WHITE, WHITE)]
	var width: int = ATLAS_WIDTH
	for image: Image in all:
		sizes.append(image.get_size())
		width = maxi(width, image.get_width() + 2 * GUTTER)
	var places: Array[Vector2i] = []
	var x: int = 0
	var y: int = 0
	var shelf: int = 0
	for size: Vector2i in sizes:
		var cell: Vector2i = size + Vector2i(2 * GUTTER, 2 * GUTTER)
		if x + cell.x > width:
			x = 0
			y += shelf
			shelf = 0
		places.append(Vector2i(x + GUTTER, y + GUTTER))
		x += cell.x
		shelf = maxi(shelf, cell.y)
	var height: int = y + shelf
	var sheet: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	sheet.fill_rect(Rect2i(places[0], sizes[0]), Color.WHITE)
	for k: int in all.size():
		sheet.blit_rect(all[k], Rect2i(Vector2i.ZERO, sizes[k + 1]), places[k + 1])
	sheet.fix_alpha_edges()
	sheet.generate_mipmaps()
	_atlas = ImageTexture.create_from_image(sheet)
	var whole := Vector2(width, height)
	_white = (Vector2(places[0]) + Vector2(sizes[0]) * 0.5) / whole
	_regions.clear()
	for k: int in all.size():
		_regions.append(Rect2(Vector2(places[k + 1]) / whole, Vector2(sizes[k + 1]) / whole))

# --- The floors ---

# Each floor as the columns lay it: one image of the box of a hex for each phase of its pattern
# a column's box begins at, its place in `_regions` kept by the floor.
func _floor_phases() -> Array[Image]:
	var out: Array[Image] = []
	var box := Vector2i(ceili(_box.size.x - 0.001), ceili(_box.size.y - 0.001))
	for id: Variant in _floors:
		_floors[id] = {}
	for column: HexColumn in _columns:
		for tile: int in _floors_of(column):
			var phase: Vector2i = _phase(column.coord, _images[tile].get_size())
			var kept: Dictionary = _floors[tile]
			if not kept.has(phase):
				kept[phase] = _images.size() + out.size()
				out.append(_repeat(_images[tile], phase, box))
	return out

# Whether a column lays a floor in a phase the atlas does not have yet.
func _floors_missing() -> bool:
	for column: HexColumn in _columns:
		for tile: int in _floors_of(column):
			if not (_floors[tile] as Dictionary).has(_phase(column.coord, _images[tile].get_size())):
				return true
	return false

# The floors a column lays: on its top, under and over its liquid.
func _floors_of(column: HexColumn) -> Array[int]:
	var out: Array[int] = []
	for tile: int in [column.top_tile, column.sheet] + Array(column.tiles) + Array(column.bed_tiles):
		if _floors.has(tile) and not out.has(tile):
			out.append(tile)
	return out

# Where in the pattern of a floor `size` pixels big the box of a hex begins, on the ground plane.
func _phase(coord: Vector2i, size: Vector2i) -> Vector2i:
	var at: Vector2 = (layout.hex_to_pixel(coord) + _box.position).round()
	return Vector2i(posmod(int(at.x), maxi(size.x, 1)), posmod(int(at.y), maxi(size.y, 1)))

# A floor repeated over a box, from its phase.
static func _repeat(image: Image, phase: Vector2i, box: Vector2i) -> Image:
	var out: Image = Image.create(box.x, box.y, false, Image.FORMAT_RGBA8)
	var size: Vector2i = image.get_size()
	var y: int = -phase.y
	while y < box.y:
		var x: int = -phase.x
		while x < box.x:
			out.blit_rect(image, Rect2i(Vector2i.ZERO, size), Vector2i(x, y))
			x += size.x
		y += size.y
	return out

# The place in the atlas of an image as a column lays it: a floor's in the column's phase.
func _region_of(tile: int, coord: Vector2i) -> Rect2:
	var kept: Dictionary = _floors.get(tile, {})
	if not kept.is_empty():
		var phase: Vector2i = _phase(coord, _images[tile].get_size())
		if kept.has(phase):
			return _regions[int(kept[phase])]
	return _regions[tile]

# --- The mesh ---

# The corners and the box of a hex from its centre, and the walls the camera sees:
# those whose side faces the bottom of the screen, each with the neighbour behind
# it and its light, left to right.
func _read_shape() -> void:
	var origin: Vector2 = layout.hex_to_pixel(Vector2i.ZERO)
	_corners = PackedVector2Array()
	for corner: Vector2 in layout.corners(Vector2i.ZERO):
		_corners.append(corner - origin)
	var lo: Vector2 = _corners[0]
	var hi: Vector2 = _corners[0]
	for corner: Vector2 in _corners:
		lo = lo.min(corner)
		hi = hi.max(corner)
	_box = Rect2(lo, hi - lo)
	var seen: Array[Dictionary] = []
	for d: int in 6:
		var dir: Vector2i = Hex.direction(d)
		var toward: Vector2 = layout.hex_to_pixel(dir) - origin
		if toward.normalized().y <= 0.01:
			continue
		var a: Vector2 = Vector2.ZERO
		var b: Vector2 = Vector2.ZERO
		var best: float = INF
		for k: int in 6:
			var p: Vector2 = _corners[k]
			var q: Vector2 = _corners[(k + 1) % 6]
			var miss: float = ((p + q) * 0.5).distance_to(toward * 0.5)
			if miss < best:
				best = miss
				a = p
				b = q
		seen.append({ "dir": dir, "a": a, "b": b, "x": toward.x })
	seen.sort_custom(func(one: Dictionary, two: Dictionary) -> bool: return float(one["x"]) < float(two["x"]))
	_faces.clear()
	for k: int in seen.size():
		var face: Dictionary = seen[k]
		face["light"] = light[mini(k, light.size() - 1)] if not light.is_empty() else 1.0
		_faces.append(face)

func _build() -> void:
	var faces: int = _faces.size()
	_points = PackedVector2Array()
	_colors = PackedColorArray()
	_uvs = PackedVector2Array()
	_indices = PackedInt32Array()
	_tint_at = PackedInt32Array()
	_tint_at.resize(_columns.size())
	_tint_at.fill(-1)
	_overlay_at = PackedInt32Array()
	_overlay_at.resize(_columns.size())
	_overlay_at.fill(-1)
	_veil_at = PackedInt32Array()
	_veil_at.resize(_columns.size())
	_veil_at.fill(-1)
	_decor_at = PackedInt32Array()
	_decor_at.resize(_columns.size())
	_decor_at.fill(-1)
	_bright = PackedFloat32Array()
	_bright.resize(_columns.size())
	_lows = PackedFloat32Array()
	_lows.resize(_columns.size() * faces)
	_behind = PackedInt32Array()
	_behind.resize(_columns.size() * faces)
	_low_level = floor_level
	_high_level = floor_level
	var keys: Array[Vector3] = []
	for i: int in _columns.size():
		var column: HexColumn = _columns[i]
		var centre: Vector2 = layout.hex_to_pixel(column.coord)
		keys.append(Vector3(centre.y, centre.x, float(i)))
		_high_level = maxf(_high_level, column.surface)
		_low_level = minf(_low_level, column.ground)
		for f: int in faces:
			_behind[i * faces + f] = int(_at.get(column.coord + (_faces[f]["dir"] as Vector2i), -1))
	keys.sort()
	for column: HexColumn in _columns:
		column.decor.sort_custom(_behind_first)
	var order := PackedInt32Array()
	for key: Vector3 in keys:
		order.append(int(key.z))
	# 1. Under the liquids: the beds and their walls, and the drowned part of every
	# wall that faces a liquid.
	for i: int in order:
		var column: HexColumn = _columns[i]
		var centre: Vector2 = layout.hex_to_pixel(column.coord)
		for f: int in faces:
			var n: int = _behind[i * faces + f]
			var other: HexColumn = _columns[n] if n >= 0 else null
			if column.liquid:
				var low: float = floor_level if other == null else (other.ground if other.liquid else NONE)
				if low > NONE:
					_wall(centre, _faces[f], low, column.ground, column.bands)
			elif other != null and other.liquid:
				_wall(centre, _faces[f], other.ground, minf(column.surface, other.surface), column.bands)
		if column.liquid:
			_hexagon(centre, column.ground, column.top)
			_images_on(centre, column.ground, column.bed_tiles, column.bed_alphas, 1.0, column.coord)
	# 2. The liquids, one sheet, so that no two hexes stack their alpha.
	for i: int in order:
		var column: HexColumn = _columns[i]
		if not column.liquid:
			continue
		var centre: Vector2 = layout.hex_to_pixel(column.coord)
		for f: int in faces:
			if _behind[i * faces + f] < 0:
				_wall(centre, _faces[f], column.ground, column.surface, [[column.ground, column.surface, column.sheet_color]])
		_sheet(centre, column)
	# 3. Above the liquids, back to front: every solid column, and what floats.
	for i: int in order:
		var column: HexColumn = _columns[i]
		var centre: Vector2 = layout.hex_to_pixel(column.coord)
		for f: int in faces:
			var n: int = _behind[i * faces + f]
			if column.liquid:
				_lows[i * faces + f] = floor_level if n < 0 else column.surface
				continue
			var low: float = floor_level if n < 0 else _columns[n].surface
			_lows[i * faces + f] = low
			_wall(centre, _faces[f], low, column.surface, column.bands)
		var bright: float = 1.0 if column.liquid else 1.0 + lift_light * maxf(column.surface, 0.0)
		_bright[i] = bright
		if not column.liquid:
			if column.top_tile >= 0 and column.top_tile < _regions.size():
				_cut(centre, column.surface, _region_of(column.top_tile, column.coord), Color(bright, bright, bright, 1.0))
			else:
				_hexagon(centre, column.surface, _brighter(column.top, bright))
		_images_on(centre, column.surface, column.tiles, column.alphas, bright, column.coord)
		_overlay_at[i] = _points.size()
		for _k: int in column.overlays:
			_blank(centre, column.surface)
		_tint_at[i] = _points.size()
		_hexagon(centre, column.surface, Color(0.0, 0.0, 0.0, 0.0))
		_strokes_on(centre, column)
		_veil_at[i] = _points.size()
		var clear := Color(0.0, 0.0, 0.0, 0.0)
		_hexagon(centre, column.surface, clear)
		for f: int in faces:
			_band(centre + (_faces[f]["a"] as Vector2), centre + (_faces[f]["b"] as Vector2), _lows[i * faces + f], column.surface, clear)
		_decor_at[i] = _points.size()
		for entry: Array in column.decor:
			_decoration(centre, column.surface, entry, bright)

# Two decorations of a top, the one whose foot is further back first.
static func _behind_first(one: Array, two: Array) -> bool:
	var a: Vector2 = one[1]
	var b: Vector2 = two[1]
	return a.y < b.y or (a.y == b.y and a.x < b.x)

# One wall from `high` down to `low`: a band per layer, each in its colour under the
# light of its side, and a seam at each level between.
func _wall(centre: Vector2, face: Dictionary, low: float, high: float, bands: Array) -> void:
	if high - low < 0.01:
		return
	var a: Vector2 = centre + (face["a"] as Vector2)
	var b: Vector2 = centre + (face["b"] as Vector2)
	var shade: float = float(face["light"])
	var run_low: float = 0.0
	var run_high: float = 0.0
	var run_color := Color(0.0, 0.0, 0.0, 0.0)
	var running := false
	for band: Array in bands:
		var lo: float = maxf(float(band[0]), low)
		var hi: float = minf(float(band[1]), high)
		if hi - lo < 0.001:
			continue
		var color: Color = band[2]
		if running and color == run_color and absf(lo - run_high) < 0.001:
			run_high = hi
			continue
		if running:
			_band(a, b, run_low, run_high, _lit(run_color, shade))
		running = true
		run_low = lo
		run_high = hi
		run_color = color
	if running:
		_band(a, b, run_low, run_high, _lit(run_color, shade))
	var at: int = 0
	for k: int in range(int(ceilf(low + 0.0001)), int(floorf(high - 0.0001)) + 1):
		while at < bands.size() and float(bands[at][1]) < float(k) - 0.0001:
			at += 1
		if at >= bands.size():
			break
		if float(bands[at][0]) >= float(k):
			continue
		var y: float = float(k) * level
		_quad(a - Vector2(0.0, y), b - Vector2(0.0, y), b - Vector2(0.0, y - seam_width), a - Vector2(0.0, y - seam_width),
			_lit(bands[at][2], shade * seam_shade))

func _band(a: Vector2, b: Vector2, low: float, high: float, color: Color) -> void:
	var up := Vector2(0.0, high * level)
	var down := Vector2(0.0, low * level)
	_quad(a - up, b - up, b - down, a - down, color)

func _lit(color: Color, shade: float) -> Color:
	return Color(color.r * shade, color.g * shade, color.b * shade, color.a)

func _brighter(color: Color, by: float) -> Color:
	return Color(minf(color.r * by, 1.0), minf(color.g * by, 1.0), minf(color.b * by, 1.0), color.a)

func _quad(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, color: Color) -> void:
	var at: int = _points.size()
	_points.append_array([p0, p1, p2, p3])
	_colors.append_array([color, color, color, color])
	_uvs.append_array([_white, _white, _white, _white])
	_indices.append_array([at, at + 1, at + 2, at, at + 2, at + 3])

# A hex flat at a level, in one colour.
func _hexagon(centre: Vector2, at: float, color: Color) -> void:
	var first: int = _points.size()
	var lift := Vector2(0.0, at * level)
	for corner: Vector2 in _corners:
		_points.append(centre + corner - lift)
		_colors.append(color)
		_uvs.append(_white)
	for k: int in range(1, _corners.size() - 1):
		_indices.append_array([first, first + k, first + k + 1])

# Images on a top, each over the box of its hex; a floor cut to the hex, in its phase.
func _images_on(centre: Vector2, at: float, tiles: PackedInt32Array, alphas: PackedFloat32Array, bright: float, coord: Vector2i) -> void:
	var lift := Vector2(0.0, at * level)
	var lo: Vector2 = centre + _box.position - lift
	var hi: Vector2 = lo + _box.size
	for k: int in tiles.size():
		var tile: int = tiles[k]
		if tile < 0 or tile >= _images.size():
			continue
		var region: Rect2 = _regions[tile]
		var color := Color(bright, bright, bright, alphas[k] if k < alphas.size() else 1.0)
		if _floors.has(tile):
			_cut(centre, at, _region_of(tile, coord), color)
			continue
		var first: int = _points.size()
		_points.append_array([lo, Vector2(hi.x, lo.y), hi, Vector2(lo.x, hi.y)])
		_uvs.append_array([region.position, Vector2(region.end.x, region.position.y), region.end,
			Vector2(region.position.x, region.end.y)])
		_colors.append_array([color, color, color, color])
		_indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])

# An empty place for an image on a top, which `set_overlay` fills.
func _blank(centre: Vector2, at: float) -> void:
	var lo: Vector2 = centre + _box.position - Vector2(0.0, at * level)
	var hi: Vector2 = lo + _box.size
	var none := Color(0.0, 0.0, 0.0, 0.0)
	var first: int = _points.size()
	_points.append_array([lo, Vector2(hi.x, lo.y), hi, Vector2(lo.x, hi.y)])
	_uvs.append_array([_white, _white, _white, _white])
	_colors.append_array([none, none, none, none])
	_indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])

# An image of the atlas, its place `region`, laid on a hex at `at`, cut to its corners, in `color`.
func _cut(centre: Vector2, at: float, region: Rect2, color: Color) -> void:
	var first: int = _points.size()
	var lift := Vector2(0.0, at * level)
	for corner: Vector2 in _corners:
		_points.append(centre + corner - lift)
		_uvs.append(region.position + (corner - _box.position) / _box.size * region.size)
		_colors.append(color)
	for k: int in range(1, _corners.size() - 1):
		_indices.append_array([first, first + k, first + k + 1])

# A decoration standing on a top at `at`: its image, its anchor on its foot, mirrored when its
# size is, in the light of the top by its shade. Always four points, clear for an image the
# board does not have, so the veils find each decoration in its place.
func _decoration(centre: Vector2, at: float, entry: Array, bright: float) -> void:
	var tile: int = int(entry[0])
	var size: Vector2 = entry[2]
	var anchor: Vector2 = entry[3]
	var width: float = absf(size.x)
	var foot: Vector2 = centre + (entry[1] as Vector2) - Vector2(0.0, at * level)
	var left: float = anchor.x if size.x >= 0.0 else 1.0 - anchor.x
	var lo := Vector2(foot.x - left * width, foot.y - anchor.y * size.y).round()
	var hi: Vector2 = lo + Vector2(width, size.y)
	var known: bool = tile >= 0 and tile < _regions.size()
	var region: Rect2 = _regions[tile] if known else Rect2(_white, Vector2.ZERO)
	var u0: float = region.position.x if size.x >= 0.0 else region.end.x
	var u1: float = region.end.x if size.x >= 0.0 else region.position.x
	var shade: float = float(entry[4]) * bright
	var color := Color(shade, shade, shade, 1.0) if known else Color(0.0, 0.0, 0.0, 0.0)
	var first: int = _points.size()
	_points.append_array([lo, Vector2(hi.x, lo.y), hi, Vector2(lo.x, hi.y)])
	_uvs.append_array([Vector2(u0, region.position.y), Vector2(u1, region.position.y), Vector2(u1, region.end.y),
		Vector2(u0, region.end.y)])
	_colors.append_array([color, color, color, color])
	_indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])

# The surface of a liquid: its image cut to the hex, so that its neighbours never
# cover one another, in the alpha of its colour.
func _sheet(centre: Vector2, column: HexColumn) -> void:
	var tile: int = column.sheet
	if tile < 0 or tile >= _images.size():
		_hexagon(centre, column.surface, column.sheet_color)
		return
	var region: Rect2 = _region_of(tile, column.coord)
	var color := Color(1.0, 1.0, 1.0, column.sheet_color.a)
	var first: int = _points.size()
	var lift := Vector2(0.0, column.surface * level)
	for corner: Vector2 in _corners:
		_points.append(centre + corner - lift)
		_uvs.append(region.position + (corner - _box.position) / _box.size * region.size)
		_colors.append(color)
	for k: int in range(1, _corners.size() - 1):
		_indices.append_array([first, first + k, first + k + 1])

# The lines on a top, each a thin quad; one that drops runs down a wall, from the
# top to the level it falls to.
func _strokes_on(centre: Vector2, column: HexColumn) -> void:
	var lift := Vector2(0.0, column.surface * level)
	for stroke: Array in column.strokes:
		var from: Vector2 = centre + (stroke[0] as Vector2) - lift
		var to: Vector2 = centre + (stroke[1] as Vector2) - lift + Vector2(0.0, float(stroke[4]) * level)
		if from.is_equal_approx(to):
			continue
		var side: Vector2 = (to - from).normalized().orthogonal() * float(stroke[3]) * 0.5
		_quad(from - side, to - side, to + side, from + side, stroke[2])

# The colours of `set_veils` over the tops and the walls, in the points kept for them.
func _apply_veils() -> void:
	var points: int = _corners.size() + 4 * _faces.size()
	for i: int in _columns.size():
		var first: int = _veil_at[i] if i < _veil_at.size() else -1
		if first < 0:
			continue
		var color: Color = _veils.get(_columns[i].coord, Color(0.0, 0.0, 0.0, 0.0))
		for k: int in points:
			_colors[first + k] = color
		_veil_decor(i, color)

# The decorations of a column under its veil: hidden with it when it hides the column whole,
# else their colours taken toward the veil's by its alpha, as the veil takes the top's.
func _veil_decor(i: int, veil: Color) -> void:
	var first: int = _decor_at[i] if i < _decor_at.size() else -1
	if first < 0:
		return
	var decor: Array = _columns[i].decor
	for k: int in decor.size():
		var color := Color(0.0, 0.0, 0.0, 0.0)
		var tile: int = int(decor[k][0])
		if veil.a < HIDES and tile >= 0 and tile < _regions.size():
			var shade: float = float(decor[k][4]) * _bright[i]
			color = Color(lerpf(shade, veil.r, veil.a), lerpf(shade, veil.g, veil.a), lerpf(shade, veil.b, veil.a), 1.0)
		for p: int in 4:
			_colors[first + 4 * k + p] = color

# The colours of `set_tiles` over the tops, by `tint`, in the points kept for them.
func _apply_tints() -> void:
	var cover: float = clampf(tint, 0.0, 1.0)
	for i: int in _columns.size():
		var first: int = _tint_at[i] if i < _tint_at.size() else -1
		if first < 0:
			continue
		var color: Color = _tiles.get(_columns[i].coord, Color(0.0, 0.0, 0.0, 0.0))
		color.a *= cover
		for k: int in _corners.size():
			_colors[first + k] = color
