# HexCamera — a top-down board camera: WASD pans, the mouse wheel zooms.
class_name HexCamera
extends Camera2D

@export var pan_speed: float = 720.0
@export var zoom_step: float = 1.15
@export var zoom_min: float = 0.08
@export var zoom_max: float = 2.5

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
	if dir != Vector2.ZERO:
		# Divide by zoom so panning feels consistent at any zoom level.
		position += dir.normalized() * pan_speed * delta / maxf(zoom.x, 0.01)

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
