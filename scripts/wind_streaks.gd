extends Node3D
## Wind Streaks
## ---------------------------------------------------------------------------
## Shows the moving air: short lines drifting with the wind around the
## camera, each pointing the way the air moves where it is and stretched
## longer the faster it moves. They're colour coded by the air's speed:
##   blue = calm  ->  green  ->  yellow  ->  red = strong
## (the speeds for each colour are the Colour settings below). They ride the
## air itself, so flying fast through still air they rush past him, and
## hovering in a wind they stream by.
##
## Set wind_field (the scene does). Kept light for phones: one mesh drawn
## many times (a MultiMesh).
## ---------------------------------------------------------------------------

const FT := 0.3048     # meters per foot
const MPH := 1.46667   # feet per second in one mile per hour

@export_group("Streaks")
## How many streaks there are around the camera at once.
@export_range(0, 1000, 10) var count: int = 160
## How far around the camera they're spread (feet).
@export_range(20.0, 600.0, 5.0) var spread_ft: float = 120.0
## Each streak's length: the distance the air moves in this many seconds.
## Higher = longer streaks.
@export_range(0.02, 2.0, 0.01) var length_seconds: float = 0.25
## The shortest a streak gets, even in still air (feet), so calm air still
## shows (as short blue dashes).
@export_range(0.0, 20.0, 0.1) var min_length_ft: float = 2.0
## How thick the streaks are (feet).
@export_range(0.02, 2.0, 0.01) var thickness_ft: float = 0.15
## How long each streak lives before it fades and a new one appears (seconds).
@export_range(0.3, 10.0, 0.1) var life_seconds: float = 2.5
## How see-through the streaks are at their brightest (0 = invisible, 1 = solid).
@export_range(0.0, 1.0, 0.05) var opacity: float = 0.6

@export_group("Colour (air speed, mph)")
## Air this slow or slower is blue.
@export_range(0.0, 100.0, 1.0) var calm_mph: float = 3.0
## Green at this speed.
@export_range(0.0, 100.0, 1.0) var breeze_mph: float = 10.0
## Yellow at this speed.
@export_range(0.0, 150.0, 1.0) var strong_mph: float = 20.0
## Air this fast or faster is red.
@export_range(0.0, 200.0, 1.0) var gale_mph: float = 35.0

## The wind (wind_field.gd). Set by the scene.
var wind_field = null

var _mm := MultiMesh.new()
var _pos: PackedVector3Array = []    # each streak's middle (meters)
var _age: PackedFloat32Array = []
var _life: PackedFloat32Array = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.0)   # (scaled per streak)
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
	_pos.resize(count)
	_age.resize(count)
	_life.resize(count)
	for i in count:
		_age[i] = -1.0   # (placed on the first frame, once there's a camera)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or wind_field == null:
		return
	var center: Vector3 = cam.global_position
	var spread := spread_ft * FT
	for i in count:
		_age[i] += delta
		var p: Vector3 = _pos[i]
		if _age[i] < 0.0 or _age[i] > _life[i] or p.distance_to(center) > spread * 1.2:
			# A new streak somewhere around the camera, at a random point in
			# its life so they don't all fade together.
			p = center + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.6, 0.6), _rng.randf_range(-1, 1)) * spread
			_life[i] = life_seconds * _rng.randf_range(0.7, 1.3)
			_age[i] = _rng.randf_range(0.0, 0.3) * _life[i]
		var w_ft: Vector3 = wind_field.wind_at(p / FT)   # feet per second
		p += w_ft * FT * delta
		_pos[i] = p
		var mph := w_ft.length() / MPH
		var length := maxf(w_ft.length() * length_seconds, min_length_ft) * FT
		var dir := w_ft.normalized() if w_ft.length() > 0.01 else Vector3.FORWARD
		var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
		var b := Basis.looking_at(dir, up).scaled(Vector3(thickness_ft * FT, thickness_ft * FT, length))
		_mm.set_instance_transform(i, Transform3D(b, p))
		# Fade in, then out, over its life.
		var t := _age[i] / maxf(_life[i], 0.001)
		var fade := clampf(minf(t, 1.0 - t) * 5.0, 0.0, 1.0)
		var c := _colour(mph)
		c.a = opacity * fade
		_mm.set_instance_color(i, c)


## Blue (calm) -> green -> yellow -> red (strong), by air speed.
func _colour(mph: float) -> Color:
	var blue := Color(0.35, 0.6, 1.0)
	var green := Color(0.3, 0.95, 0.45)
	var yellow := Color(1.0, 0.9, 0.25)
	var red := Color(1.0, 0.3, 0.25)
	if mph <= calm_mph:
		return blue
	if mph < breeze_mph:
		return blue.lerp(green, (mph - calm_mph) / maxf(breeze_mph - calm_mph, 0.1))
	if mph < strong_mph:
		return green.lerp(yellow, (mph - breeze_mph) / maxf(strong_mph - breeze_mph, 0.1))
	if mph < gale_mph:
		return yellow.lerp(red, (mph - strong_mph) / maxf(gale_mph - strong_mph, 0.1))
	return red
