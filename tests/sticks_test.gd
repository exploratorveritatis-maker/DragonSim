extends Node
## Touch-stick check (a quick tool, not part of the game). Opens the mobile
## scene with the touch sticks, holds each stick move for real (game time),
## and measures what the dragon does. Writes res://tests/sticks_report.txt,
## then closes. Takes about a minute.

const MPH := 1.46667   # feet per second in one mile per hour

var lines: Array[String] = []
var game
var fl
var sticks


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/mobile.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	fl = game.flight
	sticks = game.sticks
	sticks.invert_pitch = false   # (the tests push up to climb)
	lines.append("controls: sticks visible %s, pen pad visible %s, pen reader on %s" % [sticks.visible, game.pad.visible, game.reader.enabled])

	# Plain glide, no sticks (baseline for the barrel roll's sideways shift).
	await _restart()
	var a := _snap()
	await _hold(Vector2.ZERO, Vector2.ZERO, 3.0)
	var glide := _since(a)
	lines.append("GLIDE 3 s, no sticks: speed %.0f -> %.0f mph, height %+.0f ft" % [a.speed, _mph(), glide.dh])

	# Throttle: right stick full up.
	await _restart()
	a = _snap()
	await _hold(Vector2.ZERO, Vector2(0, 1), 3.0)
	lines.append("THROTTLE (right up) 3 s: speed %.0f -> %.0f mph, height %+.0f ft, flap pressure %.2f" % [a.speed, _mph(), _since(a).dh, game.rig.flap_pressure])

	# Brake to a stop (right stick down), then keep holding.
	await _restart()
	a = _snap()
	var t := 0.0
	var top := -1e9
	# (Speed across the ground: once he's stopped, holding the brake drops him,
	# and the drop is speed too.)
	while Vector2(fl.velocity.x, fl.velocity.z).length() / MPH > 1.0 and t < 12.0:
		await _hold(Vector2.ZERO, Vector2(0, -1), 0.1)
		t += 0.1
		top = maxf(top, fl.position_ft.y - a.y)
	lines.append("BRAKE (right down): %.0f -> %.1f mph in %.1f s; height change while braking %+.0f ft (highest %+.0f)" % [a.speed, _mph(), t, fl.position_ft.y - a.y, top])
	var h0: float = fl.position_ft.y
	var lo := 1e9
	var hi := -1e9
	for i in 60:
		await _hold(Vector2.ZERO, Vector2(0, -1), 0.1)
		lo = minf(lo, fl.position_ft.y - h0)
		hi = maxf(hi, fl.position_ft.y - h0)
	lines.append("  ...held 6 s more (stopped, so he sinks): height %+.1f ft after 6 s (bobbing %+.1f to %+.1f ft), speed %.1f mph" % [fl.position_ft.y - h0, lo, hi, _mph()])

	# Nose up / down: left stick up / down.
	await _restart()
	a = _snap()
	await _hold(Vector2(0, 1), Vector2.ZERO, 2.0)
	lines.append("CLIMB (left up) 2 s: pitch %+.0f deg, height %+.0f ft" % [fl.pitch_deg, _since(a).dh])
	await _restart()
	a = _snap()
	await _hold(Vector2(0, -1), Vector2.ZERO, 2.0)
	lines.append("DIVE (left down) 2 s: pitch %+.0f deg, speed %.0f -> %.0f mph" % [fl.pitch_deg, a.speed, _mph()])

	# Bank turn: left stick full right.
	await _restart()
	a = _snap()
	await _hold(Vector2(1, 0), Vector2.ZERO, 3.0)
	lines.append("BANK (left full right) 3 s: turned %+.0f deg, lean %+.0f deg, height %+.0f ft" % [_since(a).turn, fl.lean_deg, _since(a).dh])

	# Yaw: right stick full right (the tail rudder), then let go.
	await _restart()
	a = _snap()
	var p0: float = fl.pitch_deg
	var pmax := -999.0
	for i in 20:
		await _hold(Vector2.ZERO, Vector2(1, 0), 0.1)
		pmax = maxf(pmax, fl.pitch_deg - p0)
	var yt := _since(a)
	lines.append("YAW (right full right) 2 s: turned %+.0f deg, speed %.0f -> %.0f mph, nose rose at most %+.0f deg, lean %+.0f deg, height %+.0f ft" % [yt.turn, a.speed, _mph(), pmax, fl.lean_deg, yt.dh])
	var t_after: float = _since(a).turn
	await _hold(Vector2.ZERO, Vector2.ZERO, 3.0)
	lines.append("  ...let go 3 s: heading moved %+.0f deg more (should stay put), lean %+.0f deg" % [_since(a).turn - t_after, fl.lean_deg])

	# Yaw while braking (right stick down-right): the sharper, slower turn.
	await _restart()
	a = _snap()
	p0 = fl.pitch_deg
	pmax = -999.0
	for i in 20:
		await _hold(Vector2.ZERO, Vector2(1, -1).normalized(), 0.1)
		pmax = maxf(pmax, fl.pitch_deg - p0)
	lines.append("YAW + BRAKE (right down-right) 2 s: turned %+.0f deg, speed %.0f -> %.0f mph, nose rose at most %+.0f deg, height %+.0f ft" % [_since(a).turn, a.speed, _mph(), pmax, _since(a).dh])

	# The brake's nose: brake 2 s from cruise.
	await _restart()
	a = _snap()
	p0 = fl.pitch_deg
	pmax = -999.0
	for i in 20:
		await _hold(Vector2.ZERO, Vector2(0, -1), 0.1)
		pmax = maxf(pmax, fl.pitch_deg - p0)
	lines.append("BRAKE NOSE (right down) 2 s: nose rose at most %+.0f deg (pitch %+.0f -> %+.0f), speed %.0f -> %.0f mph, height %+.0f ft" % [pmax, p0, fl.pitch_deg, a.speed, _mph(), _since(a).dh])

	# Barrel roll: both sticks hard right for a moment.
	await _restart()
	a = _snap()
	await _hold(Vector2(1, 0), Vector2(1, 0), 0.15)
	var roll_t := 0.15
	while sticks._roll_dir != 0 and roll_t < 6.0:
		await _hold(Vector2.ZERO, Vector2.ZERO, 0.05)
		roll_t += 0.05
	var rolled: float = sticks._roll_done
	await _hold(Vector2.ZERO, Vector2.ZERO, maxf(3.0 - roll_t, 0.0))
	var fr := _since(a)
	lines.append("BARREL ROLL RIGHT: rolled %.0f deg in %.2f s, lean after %+.0f deg; turned %+.0f deg; over %.1f s moved %+.0f ft to his right (plain glide over 3 s: %+.0f), height %+.0f ft" % [rolled, roll_t, fl.lean_deg, fr.turn, maxf(3.0, roll_t), fr.side, glide.side, fr.dh])
	await _restart()
	await _hold(Vector2(-1, 0), Vector2(-1, 0), 0.15)
	roll_t = 0.15
	while sticks._roll_dir != 0 and roll_t < 6.0:
		await _hold(Vector2.ZERO, Vector2.ZERO, 0.05)
		roll_t += 0.05
	await _hold(Vector2.ZERO, Vector2.ZERO, 0.5)
	lines.append("BARREL ROLL LEFT: rolled %.0f deg in %.2f s, lean after %+.0f deg" % [sticks._roll_done, roll_t, fl.lean_deg])

	var f := FileAccess.open("res://tests/sticks_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	get_tree().quit()


func _restart() -> void:
	_set_sticks(Vector2.ZERO, Vector2.ZERO)
	sticks._roll_dir = 0
	sticks._cruise_mph = -1.0
	sticks._accel_was = 0
	sticks._mph_avg = -1.0
	sticks._hovering = false
	sticks._hover_catch = false
	sticks._hover_sinking = false
	sticks._roll_armed = true
	fl.restart()
	await _wait(0.3)


## Holds the two sticks at these values for this many seconds of game time.
func _hold(l: Vector2, r: Vector2, seconds: float) -> void:
	_set_sticks(l, r)
	await _wait(seconds)


## (Sets the sticks' values directly, as if thumbs were down and pushed that
## far; zero = thumb lifted.)
func _set_sticks(l: Vector2, r: Vector2) -> void:
	sticks._left.value = l
	sticks._left.finger = 0 if l != Vector2.ZERO else -99
	sticks._right.value = r
	sticks._right.finger = 1 if r != Vector2.ZERO else -99


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)


func _mph() -> float:
	return fl.velocity.length() / MPH


## Where he is now: speed, height, heading direction and position.
func _snap() -> Dictionary:
	var flat: Vector3 = fl.velocity * Vector3(1, 0, 1)
	return {"speed": _mph(), "y": fl.position_ft.y, "pos": fl.position_ft, "dir": flat.normalized()}


## How far he's moved since a snapshot: height change, turn (deg, + = right)
## and sideways distance to his right of the starting direction (ft).
func _since(a: Dictionary) -> Dictionary:
	var flat: Vector3 = fl.velocity * Vector3(1, 0, 1)
	var d0: Vector3 = a.dir
	var right0 := d0.cross(Vector3.UP)
	var moved: Vector3 = fl.position_ft - a.pos
	return {"dh": fl.position_ft.y - a.y, "turn": -rad_to_deg(d0.signed_angle_to(flat.normalized(), Vector3.UP)), "side": moved.dot(right0)}
