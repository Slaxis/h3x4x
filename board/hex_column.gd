# HexColumn — one hex of a HexBoard drawn as a column, from the floor of the board
# up to its top: the bands of its walls, the colour and the images of its top and,
# when it holds a liquid, the translucent surface over its bed. Heights are in
# levels, which the board turns into pixels. Generic H3X4X (J170).
class_name HexColumn
extends RefCounted

var coord: Vector2i = Vector2i.ZERO
var ground: float = 0.0       # the level of its solid top
var surface: float = 0.0      # the level of the top seen: its ground, or the surface of its liquid
var liquid: bool = false      # a liquid fills it from its ground up to its surface, one sheet with its neighbours'
var bands: Array = []         # [low, high, Color] from the bottom up, in levels: the layers of its solid part
var top: Color = Color(0.5, 0.5, 0.5)   # the colour of its solid top, under its images
var tiles: PackedInt32Array = PackedInt32Array()       # images on the top seen, by their id in the board, first under
var alphas: PackedFloat32Array = PackedFloat32Array()  # the alpha of each
var overlays: int = 0         # places over its images for images that change while the board stands (set_overlay)
var bed_tiles: PackedInt32Array = PackedInt32Array()   # images on the solid top under its liquid
var bed_alphas: PackedFloat32Array = PackedFloat32Array()
var sheet: int = -1                                    # the image of its liquid's surface; -1 for its colour alone
var sheet_color: Color = Color(0.2, 0.4, 0.6, 0.7)     # its liquid, with the alpha of the sheet
var strokes: Array = []       # [from: Vector2, to: Vector2, Color, width, drop]: lines on the top seen, from its
                              # centre; `drop` takes the end `to` that many levels down, as water falls down a wall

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
