extends Node3D
## Speed Lines
## ---------------------------------------------------------------------------
## Lines streaking past the dragon when he flies fast, to show his speed and
## where he's heading.
##
## They're head-on to him: each line starts a little way off to one side,
## ahead of his nose, and rushes back past him at his airspeed. They bend
## along the path he'd fly if you held the sticks as they are now: turning,
## climbing or diving, his nose is swinging round at some rate, and the
## stream curves ahead of him by that same rate - a gentle curve in a gentle
## turn, a tight one in a hard turn, straight when he's flying straight.
## Below From Mph there are none; they fade in up to Full Mph.
##
## Kind sets what they show. SPEED (the white lines): his airspeed. DIVE
## BOOST and WIND BOOST (coloured sets, added beside the white ones): the
## free speed he has from diving, or from the wind (a gust hit head-on, or
## the swoop of dynamic soaring) - see Flight's Boosts settings. For these,
## how many lines there are shows how strong the boost is, from none at
## Boost From Mph to all of them at Boost Full Mph, tapering off as the
## boost fades. They follow the same bent path as the white lines.
##
## Each line is drawn as a few short straight pieces (Pieces Per Line), so it
## can bend. Set flight (the scene does). Kept light for phones: one mesh
## drawn many times (a MultiMesh).
## ---------------------------------------------------------------------------

const FT := 0.3048     # meters per foot
const MPH := 1.46667   # feet per second in one mile per hour

## What these lines show: his speed (the white lines), his dive boost, or
## his wind boost.
@export_enum("Speed", "Dive Boost", "Wind Boost") var kind: int = 0

@export_group("How many and where")
## How many lines there are at most.
@export_range(0, 400, 5) var count: int = 70
## Below this airspeed (mph), no lines.
@export_range(0.0, 200.0, 1.0) var from_mph: float = 45.0
## At this airspeed (mph) and faster, the lines are at their brightest.
@export_range(1.0, 300.0, 1.0) var full_mph: float = 100.0
## (Dive Boost and Wind Boost only:) below this much boost (mph), no lines ...
@export_range(0.0, 50.0, 0.5) var boost_from_mph: float = 2.0
## ... and with this much (mph) or more, all of them.
@export_range(1.0, 100.0, 0.5) var boost_full_mph: float = 15.0
## How far around his path the lines appear: nearest (feet) ...
@export_range(1.0, 100.0, 1.0) var near_ft: float = 10.0
## ... and furthest (feet).
@export_range(2.0, 200.0, 1.0) var far_ft: float = 30.0
## How far ahead of him new lines appear (feet). Further shows more of the
## curve ahead (a longer look at his predicted path).
@export_range(10.0, 400.0, 5.0) var ahead_ft: float = 120.0

@export_group("Looks")
## Each line's length: the distance he flies in this many seconds. Longer
## lines show the curve better; shorter ones look more like rushing specks.
@export_range(0.01, 1.0, 0.01) var length_seconds: float = 0.2
## How many straight pieces each line is made of, so it can bend. More is
## smoother but costs more to draw (count x this many pieces in all).
@export_range(1, 8, 1) var pieces_per_line: int = 4
## How thick the lines are (feet).
@export_range(0.02, 1.0, 0.01) var thickness_ft: float = 0.08
## How see-through the lines are at their brightest (0 = invisible, 1 = solid).
@export_range(0.0, 1.0, 0.05) var opacity: float = 0.3
## The lines' colour.
@export var colour: Color = Color(1, 1, 1)

@export_group("Curving with his turn")
## How much the lines curve with the way he's turning: 1 = along the path
## he'd actually fly at his current turn rate; 0 = always straight ahead of
## his nose; above 1 exaggerates the curve so gentle turns show more.
@export_range(0.0, 3.0, 0.1) var curve_amount: float = 1.0
## How long his turn rate is smoothed over (seconds), so his wingbeats'
## little wobbles don't make the lines wriggle. Shorter = the curve answers
## the sticks quicker but shakes more.
@export_range(0.0, 1.0, 0.05) var turn_smoothing_seconds: float = 0.2
## The most the curve can bend over the whole stream ahead, in degrees (so
## a very hard turn doesn't curl the lines into a knot).
@export_range(10.0, 270.0, 5.0) var max_curve_deg: float = 120.0

## The flight (flight.gd), for where he is and how fast. Set by the scene.
var flight = null

var _mm := MultiMesh.new()
# Each line's place around him: how far ahead along his path its front end
# is (feet; it goes negative once it's passed him), and how far out (feet)
# and which way round (radians) from his path. Kept like this (not as a
# place in the world) so the stream turns and bends with him.
var _along: PackedFloat32Array = []
var _out: PackedFloat32Array = []
var _round: PackedFloat32Array = []
var _live: PackedByteArray = []
var _rng := RandomNumberGenerator.new()
# How fast his nose is swinging round: the axis it turns about, times radians
# per second (smoothed). Worked out from how his nose moved since last frame.
var _turn := Vector3.ZERO
var _last_nose := Vector3.ZERO
var _pieces := 0


func _ready() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.0)   # (scaled per piece)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	box.material = mat
	_pieces = maxi(pieces_per_line, 1)
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = box
	_mm.instance_count = count * _pieces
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
	for k in count * _pieces:
		_mm.set_instance_color(k, Color(0, 0, 0, 0))


func _process(delta: float) -> void:
	if flight == null or delta <= 0.0:
		return
	# (The same time step the flight uses: it never moves him more than 0.05 s
	# in one frame, so on a slow frame these must not either, or his turn
	# rate would read too slow and the lines would race ahead of him.)
	delta = minf(delta, 0.05)
	var air: Vector3 = flight.air_velocity     # feet per second
	var air_fps := air.length()
	var strength := clampf((air_fps / MPH - from_mph) / maxf(full_mph - from_mph, 1.0), 0.0, 1.0)
	if kind != 0:
		# The boost sets how many lines (and they're at full brightness).
		var boost: float = flight.dive_boost_mph if kind == 1 else flight.wind_boost_mph
		strength = clampf((boost - boost_from_mph) / maxf(boost_full_mph - boost_from_mph, 0.1), 0.0, 1.0)
	var me: Vector3 = flight.position_ft * FT
	var dir: Vector3 = flight.nose_dir
	# His turn rate, from how far his nose swung since last frame.
	var turn_now := Vector3.ZERO
	if _last_nose != Vector3.ZERO:
		var swing := _last_nose.angle_to(dir)
		var axis := _last_nose.cross(dir)
		if swing > 0.00001 and axis.length() > 0.000001:
			turn_now = axis.normalized() * (swing / delta)
	_last_nose = dir
	var k_smooth := 1.0 if turn_smoothing_seconds <= 0.0 else 1.0 - exp(-delta / turn_smoothing_seconds)
	_turn = _turn.lerp(turn_now, k_smooth)
	# How sharply the path bends: radians per foot flown (his turn rate over
	# his speed), limited so the whole stream ahead bends at most Max Curve.
	var bend := _turn * curve_amount / maxf(air_fps, 1.0)
	var most := deg_to_rad(max_curve_deg) / maxf(ahead_ft, 1.0)
	if bend.length() > most:
		bend = bend.normalized() * most
	# Two directions square to his nose, for placing lines around his path.
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var side_a := dir.cross(up).normalized()
	var side_b := dir.cross(side_a).normalized()
	var line_ft := maxf(air_fps * length_seconds, 1.0)
	var piece_ft := line_ft / float(_pieces)
	# How many lines to show at this speed.
	var wanted := int(round(count * strength))
	for i in count:
		if _live[i] == 1:
			# Rushing back past him at his airspeed.
			_along[i] -= air_fps * delta
			# Gone once its back end is 20 feet behind him.
			if _along[i] + line_ft < -20.0:
				_live[i] = 0
		if _live[i] == 0:
			for j in _pieces:
				_mm.set_instance_color(i * _pieces + j, Color(0, 0, 0, 0))
			if i >= wanted:
				continue
			# A new line somewhere ahead of his nose, off to one side.
			_round[i] = _rng.randf() * TAU
			_out[i] = _rng.randf_range(near_ft, far_ft)
			_along[i] = _rng.randf_range(0.2, 1.0) * ahead_ft
			_live[i] = 1
		var offset := (side_a * cos(_round[i]) + side_b * sin(_round[i])) * _out[i]
		# Fading in as it appears far ahead, and out over the last stretch
		# before it's gone behind him.
		var t := clampf((_along[i] + 20.0) / (ahead_ft + 20.0), 0.0, 1.0)
		var c := colour
		var bright := strength if kind == 0 else 1.0
		c.a = opacity * bright * clampf(t * 6.0, 0.0, 1.0) * clampf((1.0 - t) * 4.0, 0.0, 1.0)
		# The line's pieces, front to back, each laid along the bent path.
		var a := _on_path(me, dir, offset, bend, _along[i])
		for j in _pieces:
			var b := _on_path(me, dir, offset, bend, _along[i] + piece_ft * float(j + 1))
			var chord := b - a
			var piece := i * _pieces + j
			if chord.length() > 0.0001:
				var look_up := Vector3.UP if absf(chord.normalized().y) < 0.95 else Vector3.RIGHT
				# (The stretch goes on the piece's own axes - long along its
				# own direction - so it's applied after turning it.)
				var shape := Basis.looking_at(chord, look_up) * Basis.from_scale(Vector3(thickness_ft * FT, thickness_ft * FT, chord.length()))
				_mm.set_instance_transform(piece, Transform3D(shape, (a + b) * 0.5))
				_mm.set_instance_color(piece, c)
			else:
				_mm.set_instance_color(piece, Color(0, 0, 0, 0))
			a = b


## Where a point of the stream is (meters, in the world): s feet along his
## predicted path (negative = behind him), and the given offset (feet) out
## from the path. The path starts at him heading along his nose and bends by
## "bend" (radians per foot, about its axis); the offset turns with it, so
## the whole stream bends like a curved tube.
func _on_path(me: Vector3, dir: Vector3, offset_ft: Vector3, bend: Vector3, s: float) -> Vector3:
	var rate := bend.length()
	if rate < 0.000001:
		return me + (dir * s + offset_ft) * FT
	var k := bend / rate
	var ang := rate * s
	# Along the path: the part of his nose's direction along the bend's axis
	# carries straight on; the rest sweeps round an arc of radius 1/rate.
	var d_along_axis := k * dir.dot(k)
	var d_round := dir - d_along_axis
	var travelled := d_along_axis * s + d_round * (sin(ang) / rate) + k.cross(d_round) * ((1.0 - cos(ang)) / rate)
	return me + (travelled + offset_ft.rotated(k, ang)) * FT
