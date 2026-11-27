# HexBoard3D — the ground of a map drawn in three dimensions (docs/H3X4X.md, board): the
# tops, the ramps and the walls of a `HexSurface` as meshes, in pieces of `chunk` by `chunk`
# hexels, so a change to a hexel builds again only the piece it is in.
#
# It knows no game. Whoever holds it says, for each hexel, the `paint` its top wears, a
# number the board maps to a material, the tints of its top and of its walls, and whether a
# sheet of liquid lies over it. What changes often, the fog and whose a hexel is, does not
# build a mesh again: it goes in `data`, a picture of one pixel a hexel that a material
# reads at `UV2`, so painting it costs a pixel.
#
# What stands on the board asks it where: `top_of(h)`, `edge_of(h, side)` and
# `pick_at(camera, point, viewport)`, the hexel under a point of the screen, by the sums of
# the surface and of a `HexCamera3D`, with no physics and no renderer.
class_name HexBoard3D
extends Node3D

## How many hexels a side a piece of the ground has.
@export var chunk: int = 8
## The material of the walls.
@export var wall_material: Material = null

## The shape of the ground it draws.
var surface: HexSurface = null
## How many pieces were built since the ground was set: the whole board once, then one for
## each piece a change touched.
var builds: int = 0

var _paints: PackedInt32Array = PackedInt32Array()      # hexel -> the paint of its top
var _tints: PackedColorArray = PackedColorArray()       # hexel -> the tint of its top
var _wall_tints: PackedColorArray = PackedColorArray()  # hexel -> the tint of its walls
var _sheets: PackedInt32Array = PackedInt32Array()      # hexel -> the paint of its sheet, -1 for none
var _sheet_heights: PackedFloat32Array = PackedFloat32Array()
var _materials: Dictionary = {}                         # paint -> Material
var _piece_of: PackedInt32Array = PackedInt32Array()    # hexel -> piece
var _hexels: Array[PackedInt32Array] = []               # piece -> its hexels
var _pieces: Array[MeshInstance3D] = []
var _data: Image = null
var _texture: ImageTexture = null
var _stale: bool = false

# --- Tools ---

## Takes the ground to draw and builds every piece. `paints` is the paint of the top of each
## hexel; set the materials first, with `set_paint`, or call `rebuild_all` after.
func set_ground(of_surface: HexSurface, paints: PackedInt32Array, build: bool = true) -> void:
	for piece: MeshInstance3D in _pieces:
		piece.queue_free()
	_pieces.clear()
	_hexels.clear()
	surface = of_surface
	_paints = paints.duplicate()
	_paints.resize(surface.count)
	_tints.resize(surface.count)
	_tints.fill(Color.WHITE)
	_wall_tints.resize(surface.count)
	_wall_tints.fill(Color.WHITE)
	_sheets.resize(surface.count)
	_sheets.fill(-1)
	_sheet_heights.resize(surface.count)
	_sheet_heights.fill(0.0)
	_piece_of.resize(surface.count)
	var across: int = ceili(float(surface.cells.x) / float(maxi(chunk, 1)))
	var down: int = ceili(float(surface.cells.y) / float(maxi(chunk, 1)))
	for _i: int in across * down:
		_hexels.append(PackedInt32Array())
		var piece := MeshInstance3D.new()
		add_child(piece)
		_pieces.append(piece)
	for h: int in surface.count:
		var cell: Vector2i = surface.cell(h)
		_piece_of[h] = cell.x / maxi(chunk, 1) + cell.y / maxi(chunk, 1) * across
		_hexels[_piece_of[h]].append(h)
	_data = Image.create(maxi(surface.cells.x, 1), maxi(surface.cells.y, 1), false, Image.FORMAT_RGBA8)
	_data.fill(Color.WHITE)
	_texture = ImageTexture.create_from_image(_data)
	_stale = false
	builds = 0
	if build:
		rebuild_all()

## The material the tops of a paint wear. It reaches the pieces at their next build.
func set_paint(paint: int, material: Material) -> void:
	_materials[paint] = material

## The paint and the tints of a hexel: its top's paint, its top's tint and its walls' tint.
## They reach the mesh when its piece is built again: `rebuild`.
func dress(h: int, paint: int, tint: Color = Color.WHITE, wall_tint: Color = Color.WHITE) -> void:
	_paints[h] = paint
	_tints[h] = tint
	_wall_tints[h] = wall_tint

## Lays a sheet of liquid over a hexel, of a paint and at a height; a paint of -1 takes it away.
func sheet(h: int, paint: int, height: float = 0.0) -> void:
	_sheets[h] = paint
	_sheet_heights[h] = height

## How high the sheet of liquid over a hexel lies, and `-INF` with none: the higher of it and
## the ground is where a line over the hexel lies.
func sheet_height(h: int) -> float:
	return _sheet_heights[h] if h >= 0 and h < _sheets.size() and _sheets[h] >= 0 else -INF

## Builds again the pieces of some hexels, each once, and says how many pieces it built.
func rebuild(hexels: PackedInt32Array) -> int:
	var touched: Dictionary = {}
	for h: int in hexels:
		if h >= 0 and h < _piece_of.size():
			touched[_piece_of[h]] = true
	for piece: Variant in touched:
		_build(int(piece))
	return touched.size()

## Builds every piece again.
func rebuild_all() -> void:
	for piece: int in _pieces.size():
		_build(piece)

## How many pieces the ground is cut in, and the piece of a hexel.
func piece_count() -> int:
	return _pieces.size()

func piece_of(h: int) -> int:
	return _piece_of[h]

## The mesh of a piece, for whoever wants to look at it; null for an empty one.
func mesh_of(piece: int) -> ArrayMesh:
	return _pieces[piece].mesh as ArrayMesh

## Writes the pixel of a hexel in the picture the materials read at `UV2`: what it means,
## its fog, whose it is, is the game's. Call `flush` when done writing.
func set_data(h: int, value: Color) -> void:
	var cell: Vector2i = surface.cell(h)
	if _data.get_pixelv(cell) != value:
		_data.set_pixelv(cell, value)
		_stale = true

## The pixel of a hexel.
func data_of(h: int) -> Color:
	return _data.get_pixelv(surface.cell(h))

## Sends the picture to the texture when it changed; says whether it did.
func flush() -> bool:
	if not _stale:
		return false
	_texture.update(_data)
	_stale = false
	return true

## The picture as a texture, one pixel a hexel, for a material's sampler.
func data_texture() -> ImageTexture:
	return _texture

## Where what stands on a hexel stands, and the line of one of its sides over the ground,
## in the space of the board's parent.
func top_of(h: int) -> Vector3:
	return transform * surface.top_of(h)

func edge_of(h: int, side: int) -> PackedVector3Array:
	var line: PackedVector3Array = surface.edge_of(h, side)
	for i: int in line.size():
		line[i] = transform * line[i]
	return line

## The hexel a ray hits first, the ray in the space of the board's parent; -1 for none.
func pick(origin: Vector3, direction: Vector3) -> int:
	if surface == null:
		return -1
	return surface.pick(transform.affine_inverse() * origin, transform.basis.inverse() * direction)

## The hexel under a point of a view of the size `viewport`, seen by a camera; -1 for none.
func pick_at(camera: HexCamera3D, point: Vector2, viewport: Vector2) -> int:
	return pick(camera.eye(), camera.ray(point, viewport))

# --- Library ---

# Builds the mesh of a piece: a surface for each paint of its tops, one for each paint of
# its sheets, and one for its walls.
func _build(piece: int) -> void:
	builds += 1
	var tops: Dictionary = {}     # paint -> SurfaceTool
	var sheets: Dictionary = {}   # paint -> SurfaceTool
	var walls := SurfaceTool.new()
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any_wall: bool = false
	var size := Vector2(maxi(surface.cells.x, 1), maxi(surface.cells.y, 1))
	for h: int in _hexels[piece]:
		var at: Vector2 = (Vector2(surface.cell(h)) + Vector2(0.5, 0.5)) / size
		_add(_tool(tops, _paints[h]), surface.top_triangles(h), _tints[h], at)
		var sides: PackedVector3Array = surface.wall_triangles(h)
		if not sides.is_empty():
			_add(walls, sides, _wall_tints[h], at)
			any_wall = true
		if _sheets[h] >= 0:
			var lying := PackedVector3Array()
			var middle: Vector2 = surface.centre(h)
			var around: PackedVector3Array = PackedVector3Array()
			for c: int in HexSurface.SIDES:
				var corner: Vector3 = surface.corner(h, c)
				around.append(Vector3(corner.x, _sheet_heights[h], corner.z))
			for c: int in HexSurface.SIDES:
				lying.append_array([Vector3(middle.x, _sheet_heights[h], middle.y), around[c], around[(c + 1) % HexSurface.SIDES]])
			_add(_tool(sheets, _sheets[h]), _facing_up(lying), Color.WHITE, at)
	var mesh := ArrayMesh.new()
	for paint: Variant in tops:
		(tops[paint] as SurfaceTool).commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _materials.get(paint) as Material)
	if any_wall:
		walls.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, wall_material)
	for paint: Variant in sheets:
		(sheets[paint] as SurfaceTool).commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _materials.get(paint) as Material)
	_pieces[piece].mesh = mesh if mesh.get_surface_count() > 0 else null

# The tool that gathers the triangles of a paint, opened the first time it is asked.
func _tool(tools: Dictionary, paint: int) -> SurfaceTool:
	if not tools.has(paint):
		var gather := SurfaceTool.new()
		gather.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools[paint] = gather
	return tools[paint] as SurfaceTool

# Triangles added to a tool, each with its own normal, the tint as its colour, `UV` its
# place on the ground, x and z, and `UV2` the hexel's place in the picture of `data`.
func _add(gather: SurfaceTool, triangles: PackedVector3Array, tint: Color, at: Vector2) -> void:
	for i: int in range(0, triangles.size(), 3):
		var normal: Vector3 = (triangles[i + 2] - triangles[i]).cross(triangles[i + 1] - triangles[i]).normalized()
		for k: int in 3:
			var point: Vector3 = triangles[i + k]
			gather.set_normal(normal)
			gather.set_color(tint)
			gather.set_uv(Vector2(point.x, point.z))
			gather.set_uv2(at)
			gather.add_vertex(point)

# Triangles wound to face up.
func _facing_up(triangles: PackedVector3Array) -> PackedVector3Array:
	for i: int in range(0, triangles.size(), 3):
		if (triangles[i + 2] - triangles[i]).cross(triangles[i + 1] - triangles[i]).y < 0.0:
			var keep: Vector3 = triangles[i + 1]
			triangles[i + 1] = triangles[i + 2]
			triangles[i + 2] = keep
	return triangles
