# HexCamera3D — the camera of a board in three dimensions (docs/H3X4X.md, board): it looks at
# a point of the ground, `focus`, from `distance` away, turned `yaw` around it and tilted
# `pitch` above the ground, in perspective. Like `HexCamera`, it reads no input of its own:
# whoever holds the hands moves it with `pan`, `zoom_by`, `turn` and `tilt`, so a game decides
# which keys and which wheel do it.
#
# It does its own sums: `ray` is the way a point of the screen looks into the world, and
# `screen` where a point of the world falls on the screen, from its own numbers and the size
# of the view given, never from the renderer. So a run with no window picks a hexel and
# places a mark as a window does; the engine's own camera answers neither with no renderer.
class_name HexCamera3D
extends Camera3D

## How much of its distance a unit of `direction` moves the focus each second: the same on
## screen from near and from far.
@export var pan_speed: float = 0.9
## How near and how far from the focus it goes.
@export var distance_min: float = 6.0
@export var distance_max: float = 160.0
## How low and how high above the ground it looks from, in degrees.
@export var pitch_min: float = 30.0
@export var pitch_max: float = 75.0

## Where the focus may go, on the ground, x and z: `pan` and `centre` keep it in this
## rectangle, none when it has no area.
var bounds: Rect2 = Rect2()

## The point of the ground it looks at, how far from it, and the angles, in degrees: `yaw`
## 0 stands on the +z side looking toward -z, and grows as the camera goes around the
## focus toward +x, counter-clockwise seen from above.
var focus: Vector3 = Vector3.ZERO
var distance: float = 40.0
var yaw: float = 0.0
var pitch: float = 50.0

## Sent when it moved, turned, tilted or zoomed, for whoever draws by it.
signal moved

# --- Tools ---

## Moves the focus `direction` (each axis -1 to 1, x to the right of the screen and y down
## it) for `delta` seconds, along the ground, whichever way the camera is turned.
func pan(direction: Vector2, delta: float) -> void:
	var around: float = deg_to_rad(yaw)
	var right := Vector3(cos(around), 0.0, -sin(around))
	var down := Vector3(sin(around), 0.0, cos(around))
	_stand(focus + (right * direction.x + down * direction.y) * pan_speed * distance * delta, distance, yaw, pitch)

## Zooms by `factor` (above 1 closer), kept between `distance_min` and `distance_max`.
func zoom_by(factor: float) -> void:
	_stand(focus, distance / maxf(factor, 0.0001), yaw, pitch)

## Turns it around the focus by some degrees; the focus stays where it is.
func turn(degrees: float) -> void:
	_stand(focus, distance, yaw + degrees, pitch)

## Tilts it by some degrees, up when above 0, kept between `pitch_min` and `pitch_max`.
func tilt(degrees: float) -> void:
	_stand(focus, distance, yaw, pitch + degrees)

## Looks at a point of the ground, from as far and from the same angles.
func centre(point: Vector3) -> void:
	_stand(point, distance, yaw, pitch)

## Looks at a point from a distance and angles given, all at once.
func look(point: Vector3, from_distance: float, around: float, above: float) -> void:
	_stand(point, from_distance, around, above)

## Looks at the middle of a rectangle of the ground, x and z, at `height`, from as near as
## holds its four corners in a view of the size `viewport`, at the angles it has.
func fit(rect: Rect2, viewport: Vector2, height: float = 0.0) -> void:
	var middle := Vector3(rect.get_center().x, height, rect.get_center().y)
	_stand(middle, distance, yaw, pitch)
	var half: float = maxf(tan(deg_to_rad(fov / 2.0)), 0.0001)
	var aspect: float = viewport.x / maxf(viewport.y, 1.0)
	var axes: Basis = _basis()
	var far: float = 0.0
	for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var from_middle: Vector3 = Vector3(corner.x, height, corner.y) - middle
		var toward: float = from_middle.dot(axes.z)
		far = maxf(far, absf(from_middle.dot(axes.x)) / (half * aspect) + toward)
		far = maxf(far, absf(from_middle.dot(axes.y)) / half + toward)
	_stand(middle, far, yaw, pitch)

## Where the camera stands.
func eye() -> Vector3:
	var around: float = deg_to_rad(yaw)
	var above: float = deg_to_rad(pitch)
	return focus + Vector3(sin(around) * cos(above), sin(above), cos(around) * cos(above)) * distance

## How wide the ground at the focus is across a view of the size `viewport`.
func width_at_focus(viewport: Vector2) -> float:
	return 2.0 * distance * tan(deg_to_rad(fov / 2.0)) * viewport.x / maxf(viewport.y, 1.0)

## The way a point of a view of the size `viewport` looks into the world, from `eye()`.
func ray(point: Vector2, viewport: Vector2) -> Vector3:
	var half: float = tan(deg_to_rad(fov / 2.0))
	var across: float = point.x / viewport.x * 2.0 - 1.0
	var up: float = 1.0 - point.y / viewport.y * 2.0
	return (_basis() * Vector3(across * half * viewport.x / viewport.y, up * half, -1.0)).normalized()

## Where a point of the world falls on a view of the size `viewport`; `Vector2.INF` behind it.
func screen(world: Vector3, viewport: Vector2) -> Vector2:
	var half: float = tan(deg_to_rad(fov / 2.0))
	var local: Vector3 = _basis().inverse() * (world - eye())
	if local.z >= -0.0001:
		return Vector2.INF
	var across: float = local.x / -local.z / (half * viewport.x / viewport.y)
	var up: float = local.y / -local.z / half
	return Vector2((across + 1.0) / 2.0 * viewport.x, (1.0 - up) / 2.0 * viewport.y)

## How far a point of the world is in front of the camera, along its way of looking.
func depth(world: Vector3) -> float:
	return -(_basis().inverse() * (world - eye())).z

# --- Library ---

func _basis() -> Basis:
	return Basis.looking_at(focus - eye(), Vector3.UP)

# Takes its numbers, each kept in its limits, and stands where they say.
func _stand(point: Vector3, far: float, around: float, above: float) -> void:
	var before: Array = [focus, distance, yaw, pitch]
	focus = point
	if bounds.has_area():
		focus.x = clampf(focus.x, bounds.position.x, bounds.end.x)
		focus.z = clampf(focus.z, bounds.position.y, bounds.end.y)
	distance = clampf(far, distance_min, distance_max)
	yaw = fposmod(around, 360.0)
	pitch = clampf(above, pitch_min, pitch_max)
	transform = Transform3D(_basis(), eye())
	if before != [focus, distance, yaw, pitch]:
		moved.emit()
