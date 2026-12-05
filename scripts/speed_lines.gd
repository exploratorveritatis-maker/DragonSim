extends Node3D
## Speed Lines
## ---------------------------------------------------------------------------
## Lines streaking past the dragon when he flies fast, to show his speed.
## They're always head-on to him: each line starts a little way off to one
## side, ahead of his nose, and rushes straight back past him along his body
## at his airspeed, so turning or yawing swings the whole stream round with
## his nose. They stretch longer the faster he goes. Below From Mph there are
## none; they fade in up to Full Mph.
##
## Set flight (the scene does). Kept light for phones: one mesh drawn many
## times (a MultiMesh).
## ---------------------------------------------------------------------------

const FT := 0.3048     # meters per foot
const MPH := 1.46667   # feet per second in one mile per hour

## How many lines there are at most.
@export_range(0, 400, 5) var count: int = 70
## Below this airspeed (mph), no lines.
@export_range(0.0, 200.0, 1.0) var from_mph: float = 45.0
## At this airspeed (mph) and faster, the lines are at their brightest.
@export_range(1.0, 300.0, 1.0) var full_mph: float = 100.0
## How far around his path the lines appear: nearest (feet) ...
@export_range(1.0, 100.0, 1.0) var near_ft: float = 10.0
## ... and furthest (feet).
@export_range(2.0, 200.0, 1.0) var far_ft: float = 30.0
## How far ahead of him new lines appear (feet).
@export_range(10.0, 400.0, 5.0) var ahead_ft: float = 90.0
## Each line's length: the distance he flies in this many seconds.
@export_range(0.01, 1.0, 0.01) var length_seconds: float = 0.08
## How thick the lines are (feet).
@export_range(0.02, 1.0, 0.01) var thickness_ft: float = 0.12
## How see-through the lines are at their brightest (0 = invisible, 1 = solid).
@export_range(0.0, 1.0, 0.05) var opacity: float = 0.55
## The lines' colour.
@export var colour: Color = Color(1, 1, 1)

## The flight (flight.gd), for where he is and how fast. Set by the scene.
var flight = null

var _mm := MultiMesh.new()
# Each line's place around him, measured from him along his nose (feet, +
# = ahead), and how far out (feet) and which way round (radians) from his
# nose line. Kept like this (not as a place in the world) so the stream
# turns with him.
var _along: PackedFloat32Array = []
var _out: PackedFloat32Array = []
var _round: PackedFloat32Array = []
var _live: PackedByteArray = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.0)   # (scaled per line)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	box.material = mat
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = box
	_mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	_along.resize(count)
	_out.resize(count)
	_round.resize(count)
	_live.resize(count)
	for i in count:
		_live[i] = 0
		_mm.set_instance_color(i, Color(0, 0, 0, 0))


func _process(delta: float) -> void:
	if flight == null:
		return
	var air: Vector3 = flight.air_velocity     # feet per second
	var air_fps := air.length()
	var strength := clampf((air_fps / MPH - from_mph) / maxf(full_mph - from_mph, 1.0), 0.0, 1.0)
	var me: Vector3 = flight.position_ft * FT
	var dir: Vector3 = flight.nose_dir
	# Two directions square to his nose, for placing lines around it.
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var side_a := dir.cross(up).normalized()
	var side_b := dir.cross(side_a).normalized()
	var length := maxf(air_fps * length_seconds, 1.0) * FT
	# (The stretch goes on the line's own axes - long along its own
	# direction - so it's applied after turning it, not along the world's.)
	var shape := Basis.looking_at(dir, up) * Basis.from_scale(Vector3(thickness_ft * FT, thickness_ft * FT, length))
	# How many lines to show at this speed.
	var wanted := int(round(count * strength))
	for i in count:
		if _live[i] == 1:
			# Rushing back past him at his airspeed.
			_along[i] -= air_fps * delta
			# Gone once it's 20 feet behind him.
			if _along[i] < -20.0:
				_live[i] = 0
		if _live[i] == 0:
			_mm.set_instance_color(i, Color(0, 0, 0, 0))
			if i >= wanted:
				continue
			# A new line somewhere ahead of his nose, off to one side.
			_round[i] = _rng.randf() * TAU
			_out[i] = _rng.randf_range(near_ft, far_ft)
			_along[i] = _rng.randf_range(0.2, 1.0) * ahead_ft
			_live[i] = 1
		var p := me + (dir * _along[i] + (side_a * cos(_round[i]) + side_b * sin(_round[i])) * _out[i]) * FT
		_mm.set_instance_transform(i, Transform3D(shape, p))
		# Fading in as it appears far ahead, and out over the last stretch
		# before it's gone behind him.
		var t := clampf((_along[i] + 20.0) / (ahead_ft + 20.0), 0.0, 1.0)
		var c := colour
		c.a = opacity * strength * clampf(t * 6.0, 0.0, 1.0) * clampf((1.0 - t) * 4.0, 0.0, 1.0)
		_mm.set_instance_color(i, c)
