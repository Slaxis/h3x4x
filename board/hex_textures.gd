# HexTextures — light procedural texture overlay rendered on top of
# a HexBoard. Each tile gets ~3-5 small marks at its centre that
# distinguish the terrain at a glance (waves for water, tufts for
# grass, cracks for rock, etc.) without committing to PNG sprites
# yet. Generic H3X4X — feed it { coord -> { pattern, color } }.
class_name HexTextures
extends Node2D

enum Pattern { NONE, WAVY, DOTS, TUFTS, CRACKS, SPECKLES, BLOBS, FLAME }

var layout: HexLayout = HexLayout.new()

var _tiles: Dictionary = {}    # Vector2i -> { pattern: int, color: Color }
# Viewport culling — only tiles whose centre falls inside this rect
# render. An empty (size 0) rect disables culling (draws everything,
# the default). Callers update on camera move to keep the draw cost
# proportional to what's actually on screen.
var _visible_rect: Rect2 = Rect2()

func set_tiles(tiles: Dictionary) -> void:
	_tiles = tiles
	queue_redraw()

func set_visible_rect(rect: Rect2) -> void:
	_visible_rect = rect
	queue_redraw()

func _draw() -> void:
	var cull: bool = _visible_rect.size.x > 0.0 and _visible_rect.size.y > 0.0
	for coord: Vector2i in _tiles:
		var entry: Dictionary = _tiles[coord]
		var pattern: int = int(entry.get("pattern", Pattern.NONE))
		if pattern == Pattern.NONE:
			continue
		var centre: Vector2 = layout.hex_to_pixel(coord)
		if cull and not _visible_rect.has_point(centre):
			continue
		var color: Color = entry.get("color", Color.WHITE)
		_render(centre, pattern, color, coord)

func _render(c: Vector2, pattern: int, col: Color, seed_coord: Vector2i) -> void:
	# Radius proxy — tile half-size in pixels.
	var r: float = layout.size.x
	match pattern:
		Pattern.WAVY:
			_wavy(c, r, col)
		Pattern.DOTS:
			_dots(c, r, col, seed_coord)
		Pattern.TUFTS:
			_tufts(c, r, col)
		Pattern.CRACKS:
			_cracks(c, r, col, seed_coord)
		Pattern.SPECKLES:
			_speckles(c, r, col, seed_coord)
		Pattern.BLOBS:
			_blobs(c, r, col, seed_coord)
		Pattern.FLAME:
			_flame(c, r, col)

func _rng_for(seed_coord: Vector2i, salt: int) -> RandomNumberGenerator:
	# Deterministic — same tile always draws the same texture.
	var rng := RandomNumberGenerator.new()
	rng.seed = (seed_coord.x * 73856093) ^ (seed_coord.y * 19349663) ^ salt
	return rng

# --- patterns ---

func _wavy(c: Vector2, r: float, col: Color) -> void:
	# Short sine-wave line — the iconic "water" hint. 8 segments is
	# enough to read as a wave at the canvas size we target.
	var w: float = r * 0.55
	var pts: PackedVector2Array = PackedVector2Array()
	var n: int = 8
	for i: int in n + 1:
		var t: float = float(i) / float(n)
		var x: float = c.x - w * 0.5 + w * t
		var y: float = c.y + sin(t * TAU) * r * 0.07
		pts.append(Vector2(x, y))
	draw_polyline(pts, col, 1.2, true)

func _dots(c: Vector2, r: float, col: Color, seed_coord: Vector2i) -> void:
	# Sparse fine dots — sand / desert.
	var rng: RandomNumberGenerator = _rng_for(seed_coord, 0x5A6B)
	for _i: int in 2:
		var dx: float = rng.randf_range(-r * 0.32, r * 0.32)
		var dy: float = rng.randf_range(-r * 0.32, r * 0.32)
		draw_circle(c + Vector2(dx, dy), 1.5, col)

func _tufts(c: Vector2, r: float, col: Color) -> void:
	# Two vertical short blades — grass.
	var sp: float = r * 0.20
	for i: int in 2:
		var x: float = c.x + (float(i) - 0.5) * sp
		draw_line(Vector2(x, c.y + r * 0.10), Vector2(x, c.y - r * 0.12), col, 1.2)

func _cracks(c: Vector2, r: float, col: Color, seed_coord: Vector2i) -> void:
	# Two diagonal short cracks — rock.
	var rng: RandomNumberGenerator = _rng_for(seed_coord, 0x1F2D)
	for _i: int in 2:
		var ang: float = rng.randf_range(-PI * 0.35, PI * 0.35) + (PI * 0.25 if _i == 0 else -PI * 0.25)
		var len_: float = r * 0.35
		var off: float = rng.randf_range(-r * 0.15, r * 0.15)
		var d := Vector2(cos(ang), sin(ang))
		var p0: Vector2 = c + Vector2(off, off * 0.5) - d * len_ * 0.5
		var p1: Vector2 = c + Vector2(off, off * 0.5) + d * len_ * 0.5
		draw_line(p0, p1, col, 1.3)

func _speckles(c: Vector2, r: float, col: Color, seed_coord: Vector2i) -> void:
	# A handful of tiny dots — ice crystals.
	var rng: RandomNumberGenerator = _rng_for(seed_coord, 0x9E27)
	for _i: int in 4:
		var dx: float = rng.randf_range(-r * 0.34, r * 0.34)
		var dy: float = rng.randf_range(-r * 0.34, r * 0.34)
		draw_circle(c + Vector2(dx, dy), 0.9, col)

func _blobs(c: Vector2, r: float, col: Color, seed_coord: Vector2i) -> void:
	# One or two irregular puddle blobs — mud / wetland.
	var rng: RandomNumberGenerator = _rng_for(seed_coord, 0x3B5A)
	for _i: int in 2:
		var dx: float = rng.randf_range(-r * 0.18, r * 0.18)
		var dy: float = rng.randf_range(-r * 0.18, r * 0.18)
		var rr: float = rng.randf_range(r * 0.10, r * 0.18)
		draw_circle(c + Vector2(dx, dy), rr, col)

func _flame(c: Vector2, r: float, col: Color) -> void:
	# A central glow with a brighter core — lava.
	draw_circle(c, r * 0.20, col)
	draw_circle(c, r * 0.10, Color(min(col.r + 0.30, 1.0), min(col.g + 0.30, 1.0), min(col.b + 0.30, 1.0), col.a))
