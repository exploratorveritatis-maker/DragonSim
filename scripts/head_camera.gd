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

@export_group("Tight spaces (density-field land)")
## On land built from a density field (the canyon leg), rock between the
## head and the camera pulls the camera in along its arm, so it never pops
## up over a spire or a cliff. It pulls in quickly, so you're never looking
## at the inside of the rock ...
@export_range(1.0, 60.0, 0.5) var pull_in_speed: float = 20.0
## ... and lets back out slowly (feet per second), so it doesn't pump in and
## out as spires flash past.
@export_range(5.0, 300.0, 5.0) var let_out_ft_per_s: float = 40.0
## In a tight place the arm shortens on its own: down to this length (feet)
## when rock is this close to his head (feet), back to full length when the
## nearest rock is at least Roomy Ft away. A short arm sees round less rock.
@export_range(5.0, 100.0, 1.0) var tight_arm_ft: float = 20.0
@export_range(5.0, 300.0, 5.0) var tight_ft: float = 30.0
@export_range(10.0, 600.0, 5.0) var roomy_ft: float = 160.0
## How smoothly that happens (higher = quicker).
@export_range(0.1, 10.0, 0.1) var tight_follow: float = 1.5

var _pos := Vector3.ZERO
var _arm_room_ft := 1e9   # how far out the arm can reach before rock (feet)
var _tight_arm_ft := -1.0 # the arm's length for how tight it is round him (feet)
var _look_at := Vector3.ZERO
var _started := false


func _process(delta: float) -> void:
	if rig == null or rig.skeleton == null:
		return
	var head := rig.get_head_transform()
	var up := rig.get_up_world()
	var mount := head.origin + up * mount_height_ft * 0.3048
	var look_dir := -head.basis.z  # along the snout
	# The arm points back from the look direction, raised by arm_raise_degrees.
	var right := look_dir.cross(up)
	if right.length() < 0.001:
		right = rig.get_forward_world().cross(up)
	right = right.normalized()
	var arm_dir := (-look_dir).rotated(right, -deg_to_rad(arm_raise_degrees)).normalized()
	var want_pos := mount + arm_dir * arm_length_ft * 0.3048
	if not _started:
		_pos = want_pos
		_look_at = mount
		_started = true
	_pos = _pos.lerp(want_pos, 1.0 - exp(-arm_stiffness * delta))
	_look_at = _look_at.lerp(mount, 1.0 - exp(-aim_stiffness * delta))
	var shown := _pos
	if terrain != null and terrain.has_method("distance_ft"):
		shown = _in_tight_spaces(mount, delta)
	elif terrain != null:
		_pos.y = maxf(_pos.y, terrain.height_m_at(_pos) + ground_clearance_ft * 0.3048)
		shown = _pos
	global_position = shown
	if (_look_at - shown).length() > 0.01:
		look_at(_look_at, up)


## On density-field land: where the camera goes along its arm (metres),
## pulled in by rock between it and the head, and shortened in tight places
## (see the Tight Spaces settings). The arm's smoothed swing (_pos) is kept
## as it is; only how far out along it the camera sits changes.
func _in_tight_spaces(mount: Vector3, delta: float) -> Vector3:
	var mount_ft := mount / 0.3048
	var off := (_pos - mount) / 0.3048
	var full := off.length()
	if full < 0.01:
		return _pos
	var dir := off / full
	# How tight it is round his head: the arm shortens smoothly.
	var room: float = terrain.distance_ft(mount_ft)
	var want := lerpf(minf(tight_arm_ft, full), full, smoothstep(tight_ft, roomy_ft, room))
	if _tight_arm_ft < 0.0:
		_tight_arm_ft = want
	_tight_arm_ft = lerpf(_tight_arm_ft, want, 1.0 - exp(-tight_follow * delta))
	var reach := minf(full, _tight_arm_ft)
	# Rock along the arm: step out from the head, as far as the rock allows
	# (each step as long as the distance to the nearest rock, so it can't
	# step into it), keeping the camera Ground Clearance Ft clear of it.
	var t := 0.0
	var clear := maxf(ground_clearance_ft, 1.0)
	var free := reach
	for _k in 24:
		var d: float = terrain.distance_ft(mount_ft + dir * t)
		if d < clear:
			free = maxf(t - clear, 0.0)
			break
		t += maxf(d - clear * 0.5, 1.0)
		if t >= reach:
			break
	# In fast, out slowly.
	if free < _arm_room_ft:
		_arm_room_ft = lerpf(_arm_room_ft, free, 1.0 - exp(-pull_in_speed * delta))
		_arm_room_ft = minf(_arm_room_ft, free + 2.0)
	else:
		_arm_room_ft = minf(_arm_room_ft + let_out_ft_per_s * delta, free)
	return mount + dir * minf(reach, _arm_room_ft) * 0.3048
