extends Node
class_name DragonBreath
## DragonBreath
## ---------------------------------------------------------------------------
## The breath weapon. One button drives it:
##   - Tap (press and let go quicker than tap_threshold): a FIREBALL. It
##     tracks lock_target if one is set; otherwise it flies straight out of
##     his mouth.
##   - Hold: once the button has been held for tap_threshold, he breathes a
##     FLAMETHROWER stream for as long as you keep holding it - up to his
##     lungs' worth (lung_capacity x stream_per_inhale seconds of flame).
##     Letting go stops it.
##   - When the shot or the stream is done, his jaw closes.
##   - Then a cooldown runs: cooldown_multiplier times how long the button
##     was held (a fireball counts as tap_threshold, so 2 x 0.25 = 0.5 s).
##
## Call set_button(pressed) every frame from the controls.
## This node writes the breath pose weights into the DragonRig.
## ---------------------------------------------------------------------------

@export_group("Timing")
## Holding longer than this (seconds) turns a fireball into a stream: the
## stream starts the moment the button has been held this long.
@export_range(0.05, 1.0, 0.01) var tap_threshold: float = 0.25
## His lungs, in seconds of breath. Also scales fireball power. A held stream
## lasts at most this times Stream Per Inhale.
@export_range(0.5, 10.0, 0.1) var lung_capacity: float = 3.0
## Seconds of flame his lungs hold, per second of Lung Capacity.
@export_range(0.2, 3.0, 0.05) var stream_per_inhale: float = 1.0
## Cooldown = this times the hold time (a fireball counts as tap_threshold).
@export_range(0.0, 5.0, 0.1) var cooldown_multiplier: float = 2.0

@export_group("Fireball")
## Fireball speed in feet per second.
@export_range(20.0, 600.0, 5.0) var fireball_speed_ft: float = 180.0
## How sharply a fireball turns toward a locked target (degrees per second).
@export_range(0.0, 720.0, 5.0) var fireball_turn_rate: float = 120.0
## Fireball power per second of lung capacity (feeds its size and, later, damage).
@export_range(0.1, 10.0, 0.1) var fireball_power_per_lung_second: float = 1.0
## How long the jaw stays open for a fireball spit (seconds).
@export_range(0.05, 1.0, 0.01) var spit_time: float = 0.2
## Seconds before a fireball fades out if it hits nothing.
@export_range(0.5, 10.0, 0.1) var fireball_life: float = 3.0

@export_group("Jaw")
## How fast the jaw opens and closes (higher = snappier).
@export_range(1.0, 40.0, 0.5) var jaw_speed: float = 18.0

## Set this to a Node3D to make fireballs track it (lock-on). Leave empty to fire straight.
var lock_target: Node3D = null
## How fast the dragon himself is moving, in meters per second (set every
## frame by whoever flies him). Fireballs are launched with this speed added,
## the way anything thrown from a moving body keeps that body's speed - so in
## a fast dive he can't catch up with his own fireball.
var carrier_velocity := Vector3.ZERO
## The land (world_terrain.gd), if any: fireballs burst when they hit it.
## Set by the scene.
var terrain = null

enum State { READY, INHALING, SPITTING, STREAMING, COOLDOWN }
var state: State = State.READY
var held := 0.0          # seconds of inhale so far
var stream_left := 0.0
var stream_total := 0.0
var spit_left := 0.0
var cooldown_left := 0.0
var _button := false

@onready var rig: DragonRig = get_parent()
var _stream: CPUParticles3D


func _ready() -> void:
	_stream = _make_stream_particles()
	get_tree().current_scene.add_child.call_deferred(_stream)


func set_button(pressed: bool) -> void:
	_button = pressed


func _process(delta: float) -> void:
	var jaw_target := 0.0
	match state:
		State.READY:
			if _button:
				state = State.INHALING
				held = 0.0
		State.INHALING:
			# A quick breath in while we find out whether it's a tap or a hold.
			held += delta
			if not _button:
				state = State.SPITTING
				spit_left = spit_time
				_fire_fireball()
			elif held >= tap_threshold:
				# Held: the flame starts now, and runs while the button is held.
				state = State.STREAMING
				stream_total = lung_capacity * stream_per_inhale
				stream_left = stream_total
		State.SPITTING:
			jaw_target = 1.0
			spit_left -= delta
			if spit_left <= 0.0:
				_start_cooldown()
		State.STREAMING:
			jaw_target = 1.0
			stream_left -= delta
			held += delta
			if stream_left <= 0.0 or not _button:
				_start_cooldown()
		State.COOLDOWN:
			cooldown_left -= delta
			if cooldown_left <= 0.0:
				state = State.READY
	_update_rig(delta, jaw_target)
	_update_stream()


func _start_cooldown() -> void:
	state = State.COOLDOWN
	cooldown_left = cooldown_multiplier * maxf(held, tap_threshold)
	held = 0.0


## Writes the breath pose weights into the rig.
func _update_rig(delta: float, jaw_target: float) -> void:
	var fill := clampf(held / maxf(tap_threshold, 0.001), 0.0, 1.0)
	var inhale := 0.0
	var exhale := 0.0
	match state:
		State.INHALING:
			inhale = fill
		State.SPITTING:
			exhale = 1.0
		State.STREAMING:
			# As the breath runs out he moves from the drawn-back inhale to the pushed-forward exhale.
			var left := stream_left / maxf(stream_total, 0.001)
			inhale = fill * left
			exhale = 1.0 - left * 0.5
	var k := 1.0 - exp(-jaw_speed * delta)
	rig.breath_inhale_weight = lerpf(rig.breath_inhale_weight, inhale, k)
	rig.breath_exhale_weight = lerpf(rig.breath_exhale_weight, exhale, k)
	rig.jaw_open_weight = lerpf(rig.jaw_open_weight, jaw_target, k)
	rig.is_breathing_fire = state == State.STREAMING or state == State.INHALING


func _fire_fireball() -> void:
	var power := fireball_power_per_lung_second * lung_capacity
	var ball := Fireball.new()
	ball.speed = fireball_speed_ft * 0.3048
	ball.turn_rate = deg_to_rad(fireball_turn_rate)
	ball.life = fireball_life
	ball.target = lock_target
	ball.radius = 0.25 + 0.08 * power
	ball.carry = carrier_velocity
	ball.terrain = terrain
	get_tree().current_scene.add_child(ball)
	ball.global_transform = rig.get_mouth_transform()


func _make_stream_particles() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = 160
	p.lifetime = 0.6
	p.direction = Vector3(0, 0, -1)
	p.spread = 9.0
	p.initial_velocity_min = 28.0
	p.initial_velocity_max = 36.0
	p.gravity = Vector3(0, 1.5, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.3))
	curve.add_point(Vector2(1, 3.0))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.95, 0.6, 1.0))
	grad.set_color(1, Color(0.9, 0.2, 0.05, 0.0))
	p.color_ramp = grad
	var mesh := SphereMesh.new()
	mesh.radius = 0.25
	mesh.height = 0.5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mesh.material = mat
	p.mesh = mesh
	p.local_coords = false
	return p


func _update_stream() -> void:
	if _stream == null or not _stream.is_inside_tree():
		return
	_stream.emitting = state == State.STREAMING
	if _stream.emitting:
		_stream.global_transform = rig.get_mouth_transform()


## A simple glowing fireball that flies straight, or curves toward a locked target.
class Fireball extends Node3D:
	var speed := 50.0
	var turn_rate := 2.0
	var life := 3.0
	var radius := 0.4
	var target: Node3D = null
	var carry := Vector3.ZERO   # the dragon's speed when it was launched, kept
	var terrain = null          # the land, so it can stop when it hits the ground

	func _ready() -> void:
		var mi := MeshInstance3D.new()
		var m := SphereMesh.new()
		m.radius = radius
		m.height = radius * 2.0
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.55, 0.1)
		m.material = mat
		mi.mesh = m
		add_child(mi)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.5, 0.15)
		light.omni_range = radius * 12.0
		add_child(light)

	func _process(delta: float) -> void:
		life -= delta
		if life <= 0.0:
			queue_free()
			return
		var fwd := -global_transform.basis.z
		if target != null and is_instance_valid(target):
			var want := (target.global_position - global_position).normalized()
			var ang := fwd.angle_to(want)
			if ang > 0.0001:
				var axis := fwd.cross(want).normalized()
				if axis.length() > 0.5:
					fwd = fwd.rotated(axis, minf(ang, turn_rate * delta))
			if global_position.distance_to(target.global_position) < radius + 1.0:
				queue_free()
				return
		global_position += (fwd * speed + carry) * delta
		if terrain != null and global_position.y < terrain.height_m_at(global_position):
			queue_free()
			return
		if absf(fwd.dot(Vector3.UP)) < 0.999:
			look_at(global_position + fwd, Vector3.UP)
