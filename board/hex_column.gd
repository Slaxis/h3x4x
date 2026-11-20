# HexColumn — one hex of a HexBoard drawn as a column, from the floor of the board
# up to its top: the bands of its walls, the colour and the images of its top and,
# when it holds a liquid, the translucent surface over its bed; and what stands on
# its top, its decorations, as trees and rocks pasted on a board (J296). Heights are
# in levels, which the board turns into pixels. Generic H3X4X (J170).
class_name HexColumn
extends RefCounted

var coord: Vector2i = Vector2i.ZERO
var ground: float = 0.0       # the level of its solid top
var surface: float = 0.0      # the level of the top seen: its ground, or the surface of its liquid
var liquid: bool = false      # a liquid fills it from its ground up to its surface, one sheet with its neighbours'
var bands: Array = []         # [low, high, Color] from the bottom up, in levels: the layers of its solid part
var top: Color = Color(0.5, 0.5, 0.5)   # the colour of its solid top, under its images
var top_tile: int = -1        # an image of the board laid on its solid top, cut to the hex; -1 for its colour alone
var tiles: PackedInt32Array = PackedInt32Array()       # images on the top seen, by their id in the board, first under
var alphas: PackedFloat32Array = PackedFloat32Array()  # the alpha of each
var overlays: int = 0         # places over its images for images that change while the board stands (set_overlay)
var bed_tiles: PackedInt32Array = PackedInt32Array()   # images on the solid top under its liquid
var bed_alphas: PackedFloat32Array = PackedFloat32Array()
var sheet: int = -1                                    # the image of its liquid's surface; -1 for its colour alone
var sheet_color: Color = Color(0.2, 0.4, 0.6, 0.7)     # its liquid, with the alpha of the sheet
var strokes: Array = []       # [from: Vector2, to: Vector2, Color, width, drop]: lines on the top seen, from its
                              # centre; `drop` takes the end `to` that many levels down, as water falls down a wall
var decor: Array = []         # [tile, foot: Vector2, size: Vector2, anchor: Vector2, shade]: images that stand on the
                              # top seen, as a tree or a rock, each with its foot at `foot` from the centre and the
                              # point `anchor` of its image (0..1, from its top left) on it; a size with a negative x
                              # draws it mirrored. The board draws them back to front, by their feet

static func make(p_coord: Vector2i, p_ground: float) -> HexColumn:
	var column := HexColumn.new()
	column.coord = p_coord
	column.ground = p_ground
	column.surface = p_ground
	return column

func add_band(low: float, high: float, color: Color) -> void:
	if high > low:
		bands.append([low, high, color])

func add_tile(tile: int, alpha: float = 1.0) -> void:
	if tile >= 0:
		tiles.append(tile)
		alphas.append(alpha)

func add_bed_tile(tile: int, alpha: float = 1.0) -> void:
	if tile >= 0:
		bed_tiles.append(tile)
		bed_alphas.append(alpha)

func add_stroke(from: Vector2, to: Vector2, color: Color, width: float, drop: float = 0.0) -> void:
	strokes.append([from, to, color, width, drop])

## Stands an image of the board on the top: its point `anchor` (0..1 of the image, from its top
## left) on `foot`, from the centre of the top, `size` pixels big (a negative x mirrors it), its
## colours by `shade`.
func add_decor(tile: int, foot: Vector2, size: Vector2, anchor: Vector2 = Vector2(0.5, 1.0), shade: float = 1.0) -> void:
	if tile >= 0:
		decor.append([tile, foot, size, anchor, shade])
