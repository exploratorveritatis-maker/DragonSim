extends Node
## Phone Tilt
## ---------------------------------------------------------------------------
## Reads how the phone is tipped (its motion sensor) and passes it on as
## phone_tilt, which turns his head while he flies (see Phone Tilt in
## pen_controls.gd). Tilt is measured from how the phone was held when the
## game started.
##
## (This used to be part of the S Pen reader. The pen is gone; this is the
## one thing from it the game still uses.)
## ---------------------------------------------------------------------------

## The controls state to write into (pen_controls.gd). Set by the scene.
var pen

## How far the phone must tip from where it was held at the start to count
## as fully tilted, in degrees.
@export_range(5.0, 90.0, 1.0) var phone_full_tilt_degrees: float = 30.0
## Flip either direction if it comes out backwards.
@export var flip_phone_forward_back: bool = false
@export var flip_phone_left_right: bool = false

var _neutral_gravity := Vector3.ZERO


func _ready() -> void:
	recenter_phone()


## Takes the way the phone is held right now as "level".
func recenter_phone() -> void:
	_neutral_gravity = Input.get_gravity().normalized()


func _process(_delta: float) -> void:
	if pen == null:
		return
	var g := Input.get_gravity()
	if g.length() < 0.1:
		return   # no motion sensor (a PC)
	if _neutral_gravity.length() < 0.1:
		recenter_phone()
	g = g.normalized()
	var full := deg_to_rad(phone_full_tilt_degrees)
	# Left/right: gravity moving along the phone's width; forward/back: along
	# its height (relative to how it was held at the start).
	var x := (asin(clampf(g.x, -1.0, 1.0)) - asin(clampf(_neutral_gravity.x, -1.0, 1.0))) / full
	var y := (asin(clampf(g.y, -1.0, 1.0)) - asin(clampf(_neutral_gravity.y, -1.0, 1.0))) / full
	x *= -1.0 if flip_phone_left_right else 1.0
	y *= -1.0 if flip_phone_forward_back else 1.0
	pen.phone_tilt = Vector2(clampf(x, -1.0, 1.0), clampf(y, -1.0, 1.0))
