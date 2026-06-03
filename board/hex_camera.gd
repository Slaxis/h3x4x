# HexCamera — a top-down board camera: WASD pans, edge-of-screen mouse
# push pans too (RTS style), and the mouse wheel zooms.
class_name HexCamera
extends Camera2D

@export var pan_speed: float = 720.0
@export var zoom_step: float = 1.15
@export var zoom_min: float = 0.08
@export var zoom_max: float = 2.5

# Edge-pan band — when the mouse sits within `edge_pan_band` pixels of
# any viewport edge, the camera pushes in that direction (RTS-style).
# Speed scales linearly from 0 at the band's outer rim to `pan_speed`
# at the very edge, so a quick brush slows the pan and pinning the
# cursor to the corner accelerates it. Disabled when the cursor leaves
# the window so the camera doesn't keep running while you alt-tab.
@export var edge_pan_band: float = 24.0
@export var edge_pan_enabled: bool = true

func _process(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		dir.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		dir.y += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		dir.x += 1.0
	# Edge-pan — additive over WASD so combining is fine (the cursor
	# at the right edge while holding D just accelerates).
	if edge_pan_enabled:
		dir += _edge_pan_vector()
	if dir != Vector2.ZERO:
		# Divide by zoom so panning feels consistent at any zoom level.
		var step: Vector2 = dir if dir.length() > 1.0 else dir
		# Normalise only when the magnitude exceeds 1.0 so the edge-pan
		# ramp (which produces values in [0..1]) keeps its soft start.
		if step.length() > 1.0:
			step = step.normalized()
		position += step * pan_speed * delta / maxf(zoom.x, 0.01)

# Returns a [-1..1] vector pushing the camera toward whichever edge
# the mouse cursor is hovering near. Outside the band, the component
# is 0. Cursor outside the viewport disables both axes (alt-tab safe).
func _edge_pan_vector() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp == null:
		return Vector2.ZERO
	var size: Vector2 = vp.get_visible_rect().size
	var mouse: Vector2 = vp.get_mouse_position()
	if mouse.x < 0.0 or mouse.y < 0.0 or mouse.x > size.x or mouse.y > size.y:
		return Vector2.ZERO
	var band: float = maxf(edge_pan_band, 1.0)
	var out := Vector2.ZERO
	if mouse.x < band:
		out.x = -(1.0 - mouse.x / band)
	elif mouse.x > size.x - band:
		out.x = 1.0 - (size.x - mouse.x) / band
	if mouse.y < band:
		out.y = -(1.0 - mouse.y / band)
	elif mouse.y > size.y - band:
		out.y = 1.0 - (size.y - mouse.y) / band
	return out

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(zoom_step)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(1.0 / zoom_step)

func _zoom_by(factor: float) -> void:
	var z: float = clampf(zoom.x * factor, zoom_min, zoom_max)
	zoom = Vector2(z, z)

# Centres on `rect` and zooms so it fits within a `viewport`-sized window.
func fit(rect: Rect2, viewport: Vector2) -> void:
	position = rect.get_center()
	if rect.size.x > 0.0 and rect.size.y > 0.0:
		var z: float = minf(viewport.x / rect.size.x, viewport.y / rect.size.y)
		z = clampf(z, zoom_min, zoom_max)
		zoom = Vector2(z, z)
