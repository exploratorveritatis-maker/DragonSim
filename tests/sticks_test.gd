extends Node
## Twin-stick check (a quick tool, not part of the game). Opens the mobile
## scene with the twin sticks, holds each stick move for real (game time),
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
	lines.append("controls: sticks visible %s, pen pad visible %s, pen reader on %s" % [sticks.visible, game.pad.visible, game.reader.enabled])

	# Plain glide, no sticks (baseline for the roll's sideways shift).
	await _restart()
	var a := _snap()
	await _hold(Vector2.ZERO, Vector2.ZERO, 3.0)
	var glide := _since(a)
	lines.append("GLIDE 3 s, no sticks: speed %.0f -> %.0f mph, height %+.0f ft" % [a.speed, _mph(), glide.dh])

	# Throttle: left stick full forward.
	await _restart()
	a = _snap()
	await _hold(Vector2(0, 1), Vector2.ZERO, 3.0)
	lines.append("THROTTLE full 3 s: speed %.0f -> %.0f mph, height %+.0f ft, flap pressure %.2f" % [a.speed, _mph(), _since(a).dh, game.rig.flap_pressure])

	# Brake to a stop, then keep holding: should hang at one height.
	await _restart()
	a = _snap()
	var t := 0.0
	var top := -1e9
	while _mph() > 1.0 and t < 12.0:
		await _hold(Vector2(0, -1), Vector2.ZERO, 0.1)
		t += 0.1
		top = maxf(top, fl.position_ft.y - a.y)
	lines.append("BRAKE full: %.0f -> %.1f mph in %.1f s; height change while braking %+.0f ft (highest %+.0f)" % [a.speed, _mph(), t, fl.position_ft.y - a.y, top])
	var h0: float = fl.position_ft.y
	var lo := 1e9
	var hi := -1e9
	for i in 60:
		await _hold(Vector2(0, -1), Vector2.ZERO, 0.1)
		lo = minf(lo, fl.position_ft.y - h0)
		hi = maxf(hi, fl.position_ft.y - h0)
	lines.append("  ...held 6 s more: height %+.1f ft after 6 s (bobbing %+.1f to %+.1f ft), speed %.1f mph" % [fl.position_ft.y - h0, lo, hi, _mph()])

	# Dive: right stick full forward.
	await _restart()
	a = _snap()
	await _hold(Vector2.ZERO, Vector2(0, 1), 2.0)
	lines.append("DIVE (right full forward) 2 s: pitch %+.0f deg, wings tucked L %.2f R %.2f, speed %.0f -> %.0f mph" % [fl.pitch_deg, game.rig.wing_left, game.rig.wing_right, a.speed, _mph()])
	await _restart()
	await _hold(Vector2.ZERO, Vector2(0, 0.6), 2.0)
	lines.append("  ...right 60%% forward (below the tuck point): pitch %+.0f deg, wings L %.2f R %.2f" % [fl.pitch_deg, game.rig.wing_left, game.rig.wing_right])

	# Climb: right stick full back.
	await _restart()
	a = _snap()
	await _hold(Vector2.ZERO, Vector2(0, -1), 2.0)
	lines.append("CLIMB (right full back) 2 s: pitch %+.0f deg, height %+.0f ft" % [fl.pitch_deg, _since(a).dh])

	# Steering: left stick full right.
	await _restart()
	a = _snap()
	await _hold(Vector2(1, 0), Vector2.ZERO, 3.0)
	lines.append("STEER (left full right) 3 s: turned %+.0f deg, lean %+.0f deg, height %+.0f ft" % [_since(a).turn, fl.lean_deg, _since(a).dh])

	# Flick right: a quick dodge roll.
	await _restart()
	a = _snap()
	await _hold(Vector2.ZERO, Vector2(1, 0), 0.12)
	var tr := 0.12
	while sticks._roll_dir != 0 and tr < 5.0:
		await _hold(Vector2.ZERO, Vector2.ZERO, 0.05)
		tr += 0.05
	var rolled: float = sticks._roll_done
	await _hold(Vector2.ZERO, Vector2.ZERO, 3.0 - tr)
	var fr := _since(a)
	lines.append("FLICK RIGHT (0.12 s): rolled %.0f deg in %.2f s, lean after %+.0f deg; over 3 s moved %+.0f ft to his right (plain glide: %+.0f), height %+.0f ft (glide %+.0f)" % [rolled, tr, fl.lean_deg, fr.side, glide.side, fr.dh, glide.dh])

	# Hold right 1.5 s, then let go: keeps rolling, then finishes the roll.
	await _restart()
	a = _snap()
	await _hold(Vector2.ZERO, Vector2(1, 0), 1.5)
	var held_roll: float = sticks._roll_done
	tr = 0.0
	while sticks._roll_dir != 0 and tr < 5.0:
		await _hold(Vector2.ZERO, Vector2.ZERO, 0.05)
		tr += 0.05
	await _hold(Vector2.ZERO, Vector2.ZERO, 0.5)
	lines.append("HOLD RIGHT 1.5 s: %.0f deg while held, %.0f deg total after letting go (+%.2f s), lean after %+.0f deg, height %+.0f ft" % [held_roll, sticks._roll_done, tr, fl.lean_deg, _since(a).dh])

	# Flick left.
	await _restart()
	await _hold(Vector2.ZERO, Vector2(-1, 0), 0.12)
	tr = 0.12
	while sticks._roll_dir != 0 and tr < 5.0:
		await _hold(Vector2.ZERO, Vector2.ZERO, 0.05)
		tr += 0.05
	await _hold(Vector2.ZERO, Vector2.ZERO, 0.5)
	lines.append("FLICK LEFT: rolled %.0f deg in %.2f s, lean after %+.0f deg" % [sticks._roll_done, tr, fl.lean_deg])

	var f := FileAccess.open("res://tests/sticks_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	get_tree().quit()


func _restart() -> void:
	_set_sticks(Vector2.ZERO, Vector2.ZERO)
	sticks._stop_roll()
	fl.restart()
	await _wait(0.3)


## Holds the two sticks at these values for this many seconds of game time.
func _hold(l: Vector2, r: Vector2, seconds: float) -> void:
	_set_sticks(l, r)
	await _wait(seconds)


func _set_sticks(l: Vector2, r: Vector2) -> void:
	sticks._left.value = l
	sticks._left.held = l != Vector2.ZERO
	sticks._right.value = r
	sticks._right.held = r != Vector2.ZERO


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()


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
