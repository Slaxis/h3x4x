# HexHatch — the top of a hex hatched in pixel art (J261): diagonal lines of whole pixels over the
# pixels of a hex, as a board draws its top, each one lit or clear, never blended, so a mark laid
# over a hexel, as the wild of a map, stays as crisp as the art under it and lets it be seen. Its
# image is the box of the hex, white on clear, that a drawer paints in a colour, its corner on a
# whole pixel: `line` pixels of each `period` across the diagonal, counted from where the box is
# drawn, so the hatching of two hexes goes on from one into the next. From afar, at a half or a
# third of the zoom, its lines are two or three times wider and as far apart, and read from the
# nearest of its mipmaps, so they stay lines of the screen and not dots. A drawer keeps one for
# its layout, its textures made once and freed with it. Generic H3X4X.
class_name HexHatch
extends RefCounted

var layout: HexLayout = null
var _textures: Dictionary = {}   # "period|line|phase" -> its texture

func _init(p_layout: HexLayout = null) -> void:
	layout = p_layout

## Draws on `canvas` the hatching of the hex at `coord`, its top `lift` pixels up the screen,
## `line` pixels of each `period` of the board, as many of the screen from afar, in `color`.
func draw(canvas: CanvasItem, coord: Vector2i, lift: float, period: int, line: int, color: Color) -> void:
	if layout == null or period <= 0 or line <= 0:
		return
	var steps: int = HexRing.steps_of(canvas)
	var at: Vector2 = (layout.hex_to_pixel(coord) + Vector2(HexRing.box(layout).position) - Vector2(0.0, lift)).round()
	var phase: int = posmod(roundi(at.x + at.y), period * steps)
	var key: String = "%d|%d|%d" % [period * steps, line * steps, phase]
	if not _textures.has(key):
		var picture: Image = image(layout, period * steps, line * steps, phase)
		picture.generate_mipmaps()
		var texture := CanvasTexture.new()
		texture.diffuse_texture = ImageTexture.create_from_image(picture)
		texture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		_textures[key] = texture
	canvas.draw_texture(_textures[key] as Texture2D, at, color)

## The hatching of a hex as an image of its box: white where a pixel's middle lies inside the hex,
## as the board draws its top, and `x + y + phase` falls in the first `line` of each `period`;
## clear elsewhere.
static func image(p_layout: HexLayout, period: int, line: int, phase: int = 0) -> Image:
	var area: Rect2i = HexRing.box(p_layout)
	var origin: Vector2 = p_layout.hex_to_pixel(Vector2i.ZERO)
	var corners := PackedVector2Array()
	for corner: Vector2 in p_layout.corners(Vector2i.ZERO):
		corners.append(corner - origin)
	var out: Image = Image.create(area.size.x, area.size.y, false, Image.FORMAT_RGBA8)
	for y: int in area.size.y:
		for x: int in area.size.x:
			if posmod(x + y + phase, maxi(period, 1)) >= line:
				continue
			if Geometry2D.is_point_in_polygon(Vector2(area.position) + Vector2(x + 0.5, y + 0.5), corners):
				out.set_pixel(x, y, Color.WHITE)
	return out
