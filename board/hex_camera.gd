# HexCamera — a top-down board camera. It reads no input of its own: whoever holds the
# hands, a game's gesture, moves it with `pan(direction, delta)` and `zoom_by(factor)`, so a
# game decides which keys, which edge of the screen and which wheel do it. Its zoom goes by
# whole steps, `whole_steps`, so pixel art keeps its pixels whole: 1, 2, 3… times closer, and a
# half, a third, a quarter… farther (J258). Generic H3X4X.
class_name HexCamera
extends Camera2D

## How far a unit of `direction` moves it each second, at zoom 1.
@export var pan_speed: float = 720.0
@export var zoom_min: float = 0.08
@export var zoom_max: float = 2.5
## Whether the zoom goes by whole steps: 1, 2, 3… and 1/2, 1/3, 1/4…
@export var whole_steps: bool = true

## Where its middle may go: `pan` keeps it in this rectangle, none when it has no area (J333).
var bounds: Rect2 = Rect2()

## Sent when `zoom_by` or `fit` changes the zoom, for whoever draws by it (J259).
signal zoomed

## Moves it `direction` (each axis -1 to 1) for `delta` seconds, the same on screen at any zoom.
func pan(direction: Vector2, delta: float) -> void:
	position += direction * pan_speed * delta / maxf(zoom.x, 0.01)
	if bounds.has_area():
		position = position.clamp(bounds.position, bounds.end)

## Zooms by `factor` (above 1 closer), kept between `zoom_min` and `zoom_max`; by whole steps, to
## the next step on the side of `factor`, and not at all past the bounds.
func zoom_by(factor: float) -> void:
	var z: float = clampf(zoom.x * factor, zoom_min, zoom_max)
	if whole_steps:
		var at: float = step_index(zoom.x)
		z = zoom_at(floori(at + 0.0001) + 1 if factor > 1.0 else ceili(at - 0.0001) - 1)
		if z > zoom_max + 0.0001 or z < zoom_min - 0.0001:
			return
	_set_zoom(z)

## Where a zoom is on the ladder of whole steps: 0 at 1, 1 at 2, -1 at 1/2, -2 at 1/3, and
## between them for a zoom off the ladder.
static func step_index(z: float) -> float:
	return z - 1.0 if z >= 1.0 else 1.0 - 1.0 / maxf(z, 0.0001)

## The zoom of a step of the ladder: 1, 2, 3… from 0 up, and 1/2, 1/3… from -1 down.
static func zoom_at(step: int) -> float:
	return float(step + 1) if step >= 0 else 1.0 / float(1 - step)

## Centres on `rect` and zooms so it fits within a `viewport`-sized window.
func fit(rect: Rect2, viewport: Vector2) -> void:
	position = rect.get_center()
	if rect.size.x > 0.0 and rect.size.y > 0.0:
		var z: float = minf(viewport.x / rect.size.x, viewport.y / rect.size.y)
		z = clampf(z, zoom_min, zoom_max)
		if whole_steps:
			z = zoom_at(floori(step_index(z) + 0.0001))
			if z < zoom_min - 0.0001:
				z = zoom_at(ceili(step_index(zoom_min) - 0.0001))
		_set_zoom(z)

# The zoom set to `z`, and `zoomed` sent when it changed.
func _set_zoom(z: float) -> void:
	var before: float = zoom.x
	zoom = Vector2(z, z)
	if not is_equal_approx(before, z):
		zoomed.emit()
