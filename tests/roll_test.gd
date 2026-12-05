extends Node
## Corkscrew check (a quick tool, not part of the game): flies touch-stick
## corkscrews and, for comparison, a plain held bank, and measures them: how
## long, how far his path turned, the force through his belly (the G his
## rider feels; negative would mean lifted out of the saddle), height and
## speed. Writes res://tests/roll_report.txt, then closes.

const MPH := 1.46667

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
	# For comparison: holding the left stick fully over (a held bank).
	for hold_s in [1.2, 2.0]:
		await _restart()
		var b := _start()
		var t := 0.0
		while t < hold_s:
			_set_sticks(Vector2(1, 0), Vector2.ZERO)
			await get_tree().process_frame
			t += minf(get_process_delta_time(), 0.05)
		_set_sticks(Vector2.ZERO, Vector2.ZERO)
		lines.append("BANK held %.1f s: path turned %+.0f deg; height %+.0f ft; speed %.0f -> %.0f mph" % [hold_s, _turned(b), fl.position_ft.y - b.y, b.speed, fl.velocity.length() / MPH])
	# Corkscrews: flicked right, flicked left, and right with the right stick
	# (tail) held over through it.
	lines.append("(frames per second: %d; times are game time)" % Engine.get_frames_per_second())
	# Each run: side, tail held, banked first (seconds of left stick before
	# the corkscrew; the turn is counted from the start of that bank).
	for run in [[1.0, false, 0.0], [-1.0, false, 0.0], [1.0, true, 0.0], [1.0, false, 0.8], [1.0, true, 0.8]]:
		var side: float = run[0]
		var tail: bool = run[1]
		var pre: float = run[2]
		await _restart()
		var b := _start()
		var tp := 0.0
		while tp < pre:
			_set_sticks(Vector2(side, 0), Vector2.ZERO)
			await get_tree().process_frame
			tp += minf(get_process_delta_time(), 0.05)
		var t := 0.0
		var g_lo := 99.0
		var g_hi := -99.0
		var trace := "   felt G:"
		var mark := 0.0
		var started := false
		while t < 6.0:
			var l := Vector2(side, 0) if t < 0.12 else Vector2.ZERO
			var r := Vector2(side, 0) if (t < 0.12 or tail) else Vector2.ZERO
			_set_sticks(l, r)
			await get_tree().process_frame
			t += minf(get_process_delta_time(), 0.05)
			if fl.corkscrew_side != 0:
				started = true
				g_lo = minf(g_lo, fl.felt_g)
				g_hi = maxf(g_hi, fl.felt_g)
				if fl.corkscrew_time >= mark:
					trace += " %.1fs %.1f" % [fl.corkscrew_time, fl.felt_g]
					mark += 0.1
			elif started:
				break
		_set_sticks(Vector2.ZERO, Vector2.ZERO)
		var cork_s: float = t
		var rolled: float = sticks._roll_done
		var turn_end := _turned(b)
		var h_end: float = fl.position_ft.y - b.y
		var v_end: float = fl.velocity.length() / MPH
		var lean_end: float = fl.lean_deg
		var after := "   after:"
		var ta := 0.0
		var ma := 0.0
		while ta < 1.0:
			await get_tree().process_frame
			ta += minf(get_process_delta_time(), 0.05)
			if ta >= ma:
				after += " %.1fs lean %+.0f roll %+.0f/s pitch %+.0f %s" % [ta, fl.lean_deg, rad_to_deg(fl.spin.z), fl.pitch_deg, "L" if sticks._level_left > 0.0 else ("T" if game.pen.pen_touching else "-")]
				ma += 0.2
		lines.append("CORKSCREW %s%s%s: rolled %.0f deg in %.2f s, came out leaning %+.0f; path turned %+.0f deg by then (%+.0f deg 1 s later, lean %+.0f); felt G %.1f to %.1f; height %+.0f ft; speed %.0f -> %.0f mph" % ["RIGHT" if side > 0 else "LEFT", " + tail held" if tail else "", (" after banking %.1f s" % pre) if pre > 0.0 else "", rolled, cork_s, lean_end, turn_end, _turned(b), fl.lean_deg, g_lo, g_hi, h_end, b.speed, v_end])
		lines.append(trace)
		lines.append(after)
	var f := FileAccess.open("res://tests/roll_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


## Where he is and which way he's going at the start of a run.
func _start() -> Dictionary:
	return {"y": fl.position_ft.y, "speed": fl.velocity.length() / MPH, "dir": (fl.velocity * Vector3(1, 0, 1)).normalized()}


## How far (degrees) his path has turned since the start: + = right.
func _turned(b: Dictionary) -> float:
	var d0: Vector3 = b.dir
	return -rad_to_deg(d0.signed_angle_to((fl.velocity * Vector3(1, 0, 1)).normalized(), Vector3.UP))


func _restart() -> void:
	_set_sticks(Vector2.ZERO, Vector2.ZERO)
	sticks._roll_dir = 0
	sticks._cruise_mph = -1.0
	sticks._accel_was = 0
	sticks._mph_avg = -1.0
	sticks._roll_armed = true
	sticks._level_left = 0.0
	fl.restart()
	await _wait(0.3)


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
