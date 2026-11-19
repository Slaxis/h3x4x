# HexCamera — a top-down board camera. It reads no input of its own: whoever holds the
# hands, a game's gesture, moves it with `pan(direction, delta)` and `zoom_by(factor)`, so a
# game decides which keys, which edge of the screen and which wheel do it. Generic H3X4X.
class_name HexCamera
extends Camera2D

## How far a unit of `direction` moves it each second, at zoom 1.
@export var pan_speed: float = 720.0
@export var zoom_min: float = 0.08
@export var zoom_max: float = 2.5

## Moves it `direction` (each axis -1 to 1) for `delta` seconds, the same on screen at any zoom.
func pan(direction: Vector2, delta: float) -> void:
	position += direction * pan_speed * delta / maxf(zoom.x, 0.01)

## Zooms by `factor` (above 1 closer), kept between `zoom_min` and `zoom_max`.
func zoom_by(factor: float) -> void:
	var z: float = clampf(zoom.x * factor, zoom_min, zoom_max)
	zoom = Vector2(z, z)

## Centres on `rect` and zooms so it fits within a `viewport`-sized window.
func fit(rect: Rect2, viewport: Vector2) -> void:
	position = rect.get_center()
	if rect.size.x > 0.0 and rect.size.y > 0.0:
		var z: float = minf(viewport.x / rect.size.x, viewport.y / rect.size.y)
		z = clampf(z, zoom_min, zoom_max)
		zoom = Vector2(z, z)
