extends Camera3D
## Head Camera
## ---------------------------------------------------------------------------
## The game camera. It works like a spring arm attached to the top of the
## dragon's head: the arm points straight back from where the head is looking,
## and the camera sits at the far end looking back along the arm at the head.
## So whatever turns the head (looking around while hovering the pen, the
## breath weapon's aim, the flying head bob) also swings the camera.
##
## Like a real spring arm it trails a little behind the head's motion, so the
## view stays steady instead of shaking with every small head movement.
## ---------------------------------------------------------------------------

## The dragon rig whose head carries the arm. Set by the scene.
var rig: DragonRig
## The land (world_terrain.gd), if any: the camera is kept above its surface.
## Set by the scene.
var terrain = null

## Length of the arm, from the top of the head to the camera, in feet.
@export_range(10.0, 300.0, 1.0) var arm_length_ft: float = 40.0
## How far above the head bone the arm is attached ("top of the head"), in feet.
@export_range(0.0, 10.0, 0.25) var mount_height_ft: float = 0.0
## Raises the arm above straight-back, in degrees, so the camera looks slightly
## down over his back instead of straight through his body.
## 0 = exactly behind the head; higher = higher view.
@export_range(-30.0, 60.0, 1.0) var arm_raise_degrees: float = 25.0
## How quickly the camera catches up with the head. Higher = stiffer arm that
## follows every head motion; lower = softer arm that smooths it out.
@export_range(0.5, 30.0, 0.5) var arm_stiffness: float = 6.0
## How quickly the camera turns to face the head. Higher = snappier.
@export_range(0.5, 30.0, 0.5) var aim_stiffness: float = 10.0
## The camera never goes lower than this above the ground, in feet (so near
## a hillside or on landing it slides up instead of going underground).
@export_range(0.0, 30.0, 0.5) var ground_clearance_ft: float = 4.0
## On: the camera rolls with him - his back is always "up" on the screen and
## the world tilts when he banks. Off: the camera keeps the horizon level -
## the world stays upright and you see him roll. (Off, when he points
## nearly straight up or down, the camera borrows his own "up" for that
## moment, so it doesn't spin round at the top of a loop.)
@export var camera_rolls_with_him := false

var _pos := Vector3.ZERO
var _look_at := Vector3.ZERO
var _started := false


func _process(delta: float) -> void:
	if rig == null or rig.skeleton == null:
		return
	var head := rig.get_head_transform()
	var up := rig.get_up_world()
	var mount := head.origin + up * mount_height_ft * 0.3048
	var look_dir := -head.basis.z  # along the snout
	# The arm points back from the look direction, raised by arm_raise_degrees
	# - raised toward the SKY, not toward the top of his back: so when he
	# rolls (onto his side to slip between a spire and a wall, say) the
	# camera stays where it was behind him instead of swinging round to
	# his side and changing your view mid-gap.
	var right := look_dir.cross(Vector3.UP)
	if right.length() < 0.05:
		# (Looking almost straight up or down: use his heading instead.)
		right = rig.get_forward_world().cross(Vector3.UP)
	if right.length() < 0.001:
		right = look_dir.cross(up)
	right = right.normalized()
	var arm_dir := (-look_dir).rotated(right, -deg_to_rad(arm_raise_degrees)).normalized()
	var want_pos := mount + arm_dir * arm_length_ft * 0.3048
	if not _started:
		_pos = want_pos
		_look_at = mount
		_started = true
	_pos = _pos.lerp(want_pos, 1.0 - exp(-arm_stiffness * delta))
	_look_at = _look_at.lerp(mount, 1.0 - exp(-aim_stiffness * delta))
	# Kept above the ground - except on land built from a density field (the
	# canyon leg), where the camera never moves for rock: rock right next to
	# it is drawn see-through instead (see density_leg.gd's Near Fade Ft).
	if terrain != null and not terrain.has_method("distance_ft"):
		_pos.y = maxf(_pos.y, terrain.height_m_at(_pos) + ground_clearance_ft * 0.3048)
	global_position = _pos
	if (_look_at - _pos).length() > 0.01:
		var view_up := up
		if not camera_rolls_with_him:
			# Level horizon: the sky's up - but looking nearly straight up or
			# down, ease over to his own up (the sky's up can't steer the
			# camera there).
			var looking := (_look_at - global_position).normalized()
			var steep := smoothstep(0.9, 0.99, absf(looking.dot(Vector3.UP)))
			view_up = Vector3.UP.lerp(up, steep)
			if view_up.length() < 0.1:
				view_up = up
			view_up = view_up.normalized()
		look_at(_look_at, view_up)
