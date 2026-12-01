extends Camera3D
class_name OrbitCamera
## A simple viewing camera for the pose test.
## Right-drag (or two-finger drag) to orbit around the dragon, mouse wheel to zoom.
## It starts behind the dragon, like the game camera will.

## What to orbit around.
var target: Node3D
## Distance from the target in feet.
@export_range(10.0, 200.0, 1.0) var distance_ft: float = 45.0
## Starting angles in degrees (0 yaw = directly behind).
@export var yaw_deg: float = 0.0
@export var pitch_deg: float = 15.0

var _forward := Vector3.FORWARD  # the dragon's forward, set by the test scene


func set_forward(fwd: Vector3) -> void:
	_forward = fwd.normalized()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
		yaw_deg -= event.relative.x * 0.3
		pitch_deg = clampf(pitch_deg + event.relative.y * 0.3, -80.0, 80.0)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance_ft = maxf(10.0, distance_ft * 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance_ft = minf(200.0, distance_ft * 1.1)


func _process(_delta: float) -> void:
	if target == null:
		return
	var center := target.global_position + Vector3.UP * 1.5
	var back := -_forward
	var dir := back.rotated(Vector3.UP, deg_to_rad(yaw_deg))
	var side := dir.cross(Vector3.UP).normalized()
	dir = dir.rotated(side, deg_to_rad(pitch_deg))
	global_position = center + dir * distance_ft * 0.3048
	look_at(center, Vector3.UP)
