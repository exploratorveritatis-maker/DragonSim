extends Node
## Hover and attitude-limit check (a quick tool, not part of the game), with
## the touch sticks: nose and lean limits (80 degrees, upside down only in a
## corkscrew), then braking to a stop, holding his place, sinking with the
## brake held, and catching the drop when it's let go. Times are game time.
## Writes res://tests/hover_report.txt, then closes.

const MPH := 1.46667

var lines: Array[String] = []
var game
var fl
var sticks
var _worst := {}
var _trace_attitude := false
var _att := ""
var _att_mark := 0.0


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/mobile.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	fl = game.flight
	sticks = game.sticks
	sticks.invert_pitch = false   # (the tests push up to climb)
	# --- Long vertical climbs: does he roll onto his side at the nose limit?
	for run in [["NOSE UP 8 s", Vector2(0, 1), Vector2.ZERO], ["NOSE UP + ACCELERATOR 8 s", Vector2(0, 1), Vector2(0, 1)], ["NOSE DOWN 8 s", Vector2(0, -1), Vector2.ZERO]]:
		await _restart()
		await _hold(run[1], run[2], 8.0, true)
		lines.append("%s: nose %+.0f to %+.0f, lean %+.0f to %+.0f, upside down: %s" % [run[0], _worst.pmin, _worst.pmax, _worst.lmin, _worst.lmax, "YES" if _worst.flip else "never"])
	# --- Braking, but letting go before he's quite stopped (3 to 6 mph).
	for let_go_at in [6.0, 3.0]:
		await _restart()
		var tb := 0.0
		while _across() > let_go_at and tb < 15.0:
			await _hold(Vector2.ZERO, Vector2(0, -1), 0.05, false)
			tb += 0.05
		var hl := "BRAKE let go at %.1f mph across:" % _across()
		var hud_lo := 999.0
		var hud_hi := 0.0
		for i in 16:
			await _hold(Vector2.ZERO, Vector2.ZERO, 0.5, false)
			var hv: float = game._hud_vel.length() / MPH
			if i >= 6:
				hud_lo = minf(hud_lo, hv)
				hud_hi = maxf(hud_hi, hv)
			if i % 2 == 1:
				hl += " %.0fs %.1f mph%s," % [0.5 * (i + 1), _across(), " (hovering)" if sticks._hovering else ""]
		hl += " | readout's speed from 3.5 s on: %.1f to %.1f mph (raw speed now %.1f, rising %+.1f ft/s)" % [hud_lo, hud_hi, _mph(), fl.velocity.y]
		lines.append(hl)
	# --- The accelerator: push = speed up, let go = keep speed, brake = slow.
	await _restart()
	var acc := "ACCELERATOR:"
	acc += " start %.1f mph;" % _mph()
	await _hold(Vector2.ZERO, Vector2.ZERO, 5.0, false)
	acc += " no sticks 5 s -> %.1f;" % _mph()
	var tp := "   during the full push:"
	for i in 8:
		await _hold(Vector2.ZERO, Vector2(0, 1), 0.25, false)
		tp += " %.2fs %.1f mph (beat %.2f, kept %.1f, touching %s, r %s)" % [0.25 * (i + 1), _mph(), game.pen.pen_pressure, sticks._cruise_mph, str(game.pen.pen_touching), str(sticks._right.output(sticks.center_dead_zone))]
	acc += " full push 2 s -> %.1f;" % _mph()
	var kept := _mph()
	var lo := kept
	var hi := kept
	var tr := "   after letting go of the full push:"
	for i in 10:
		await _hold(Vector2.ZERO, Vector2.ZERO, 0.5, false)
		lo = minf(lo, _mph())
		hi = maxf(hi, _mph())
		tr += " %.1fs %.1f mph (beat %.2f, kept %.1f)" % [0.5 * (i + 1), _mph(), game.pen.pen_pressure, sticks._cruise_mph]
	acc += " let go 5 s -> %.1f (ranged %.1f to %.1f);" % [_mph(), lo, hi]
	await _hold(Vector2.ZERO, Vector2(0, 0.5), 2.0, false)
	acc += " half push 2 s -> %.1f;" % _mph()
	await _hold(Vector2.ZERO, Vector2.ZERO, 3.0, false)
	acc += " let go 3 s -> %.1f;" % _mph()
	await _hold(Vector2.ZERO, Vector2(0, -1), 1.0, false)
	acc += " brake 1 s -> %.1f;" % _mph()
	kept = _mph()
	await _hold(Vector2.ZERO, Vector2.ZERO, 5.0, false)
	acc += " let go 5 s -> %.1f (was %.1f);" % [_mph(), kept]
	lines.append(acc)
	lines.append(tp)
	lines.append(tr)
	await _restart()
	var y0: float = fl.position_ft.y
	await _hold(Vector2.ZERO, Vector2.ZERO, 5.0, false)
	lines.append("  ...height over 5 s holding speed with no sticks: %+.1f ft, nose %+.0f" % [fl.position_ft.y - y0, fl.pitch_deg])
	# --- The nose and lean limits.
	for run in [["NOSE UP (left stick full up 4 s)", Vector2(0, 1), Vector2.ZERO], ["NOSE DOWN (left stick full down 4 s)", Vector2(0, -1), Vector2.ZERO], ["NOSE UP + THROTTLE 4 s", Vector2(0, 1), Vector2(0, 1)], ["BANK (left stick full right 4 s)", Vector2(1, 0), Vector2.ZERO], ["BANK + NOSE UP (left stick up-right 4 s)", Vector2(1, 1).normalized(), Vector2.ZERO]]:
		await _restart()
		_trace_attitude = run[0].begins_with("NOSE UP + THROTTLE")
		_att = "   trace:"
		await _hold(run[1], run[2], 4.0, true)
		if _trace_attitude:
			lines.append(_att)
		lines.append("%s: nose %+.0f to %+.0f deg, lean %+.0f to %+.0f deg, upside down: %s" % [run[0], _worst.pmin, _worst.pmax, _worst.lmin, _worst.lmax, "YES" if _worst.flip else "never"])
	await _restart()
	await _hold(Vector2(1, 0), Vector2(1, 0), 0.12, true)
	await _hold(Vector2.ZERO, Vector2.ZERO, 2.0, true)
	lines.append("CORKSCREW still: rolled %.0f deg, lean %+.0f to %+.0f (upside down: %s)" % [sticks._roll_done, _worst.lmin, _worst.lmax, "yes, as it should" if _worst.flip else "NO"])
	# --- Inverted pitch, and letting go keeps his nose angle.
	sticks.invert_pitch = true
	for run in [["pulled DOWN (inverted = climb)", Vector2(0, -1), 0.5], ["pushed UP (inverted = dive)", Vector2(0, 1), 0.5], ["pulled DOWN longer", Vector2(0, -1), 1.0]]:
		await _restart()
		await _hold(run[1], Vector2.ZERO, run[2], true)
		var at_go: float = fl.pitch_deg
		var line := "INVERTED, left stick %s %.1f s, then let go: nose %+.0f at let-go" % [run[0], run[2], at_go]
		for wait in [0.5, 1.0, 1.5, 2.0]:
			await _hold(Vector2.ZERO, Vector2.ZERO, 0.5, false)
			line += ", %+.0f after %.1f s" % [fl.pitch_deg, wait]
		line += " (lean %+.0f, %.0f mph)" % [fl.lean_deg, fl.velocity.length() / MPH]
		lines.append(line)
	# A corkscrew flicked and let go: he should come back to the climb he had
	# (level), not keep the nose-low angle the spiral leaves him at.
	await _restart()
	await _hold(Vector2(1, 0), Vector2(1, 0), 0.12, true)
	var cl := "CORKSCREW flicked then let go: nose"
	for wait in [1.0, 2.0, 3.0, 4.0]:
		await _hold(Vector2.ZERO, Vector2.ZERO, 1.0, false)
		cl += " %+.0f after %.0f s," % [fl.pitch_deg, wait]
	lines.append(cl + " lean %+.0f" % fl.lean_deg)
	sticks.invert_pitch = false
	# --- Braking to a stop.
	await _restart()
	var t := 0.0
	while _across() >= sticks.hover_stop_mph and t < 15.0:
		await _hold(Vector2.ZERO, Vector2(0, -1), 0.05, false)
		t += 0.05
	lines.append("BRAKE to under %.1f mph: %.1f s, hovering: %s" % [sticks.hover_stop_mph, t, str(sticks._hovering)])
	# Brake let go, no fingers: holds his place?
	var p0: Vector3 = fl.position_ft
	await _trace("  let go 4 s", Vector2.ZERO, Vector2.ZERO, 4.0, p0)
	# Brake let go, left stick touched (centered-ish) - touching but not braking.
	p0 = fl.position_ft
	await _trace("  left stick touched (tiny nudge) 3 s", Vector2(0.0, 0.05), Vector2.ZERO, 3.0, p0)
	# Brake held at a stop: sinks.
	p0 = fl.position_ft
	await _trace("  brake held 3 s (drop)", Vector2.ZERO, Vector2(0, -1), 3.0, p0)
	# Let go: catches the drop, then holds.
	p0 = fl.position_ft
	await _trace("  brake let go 4 s (catch, then hold)", Vector2.ZERO, Vector2.ZERO, 4.0, p0)
	# Throttle: flies off.
	p0 = fl.position_ft
	await _trace("  throttle 3 s", Vector2.ZERO, Vector2(0, 1), 3.0, p0)
	var f := FileAccess.open("res://tests/hover_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _mph() -> float:
	return fl.velocity.length() / MPH


func _across() -> float:
	return Vector2(fl.velocity.x, fl.velocity.z).length() / MPH


## Holds the sticks for a while, keeping track of his most extreme angles.
func _hold(l: Vector2, r: Vector2, seconds: float, reset_worst: bool) -> void:
	if reset_worst:
		_worst = {"pmin": 999.0, "pmax": -999.0, "lmin": 999.0, "lmax": -999.0, "flip": false}
	var t := 0.0
	_att_mark = 0.0
	while t < seconds:
		_set_sticks(l, r)
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
		if not _worst.is_empty():
			_worst.pmin = minf(_worst.pmin, fl.pitch_deg)
			_worst.pmax = maxf(_worst.pmax, fl.pitch_deg)
			_worst.lmin = minf(_worst.lmin, fl.lean_deg)
			_worst.lmax = maxf(_worst.lmax, fl.lean_deg)
			if (fl.attitude * Vector3.UP).y < 0.0:
				_worst.flip = true
			if _trace_attitude and t >= _att_mark:
				_att += " | %.2fs nose %+.0f lean %+.0f up.y %.2f %.0f mph hang %.2f" % [t, fl.pitch_deg, fl.lean_deg, (fl.attitude * Vector3.UP).y, fl.velocity.length() / MPH, fl.hang_pose]
				_att_mark = t + 0.25


## Holds the sticks and writes how his height, place and speed went.
func _trace(label: String, l: Vector2, r: Vector2, seconds: float, p0: Vector3) -> void:
	var line := label + ":"
	var t := 0.0
	var mark := 0.0
	var lowest := 0.0
	while t < seconds:
		_set_sticks(l, r)
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
		lowest = minf(lowest, fl.position_ft.y - p0.y)
		if t >= mark:
			var d: Vector3 = fl.position_ft - p0
			line += " | %.1fs height %+.1f ft, moved %.1f ft, rising %+.1f ft/s, %.1f mph" % [t, d.y, Vector2(d.x, d.z).length(), fl.velocity.y, _across()]
			mark += 0.5
	var dd: Vector3 = fl.position_ft - p0
	line += " || end: height %+.1f ft (lowest %+.1f), moved %.1f ft across, %.1f mph, nose %+.0f, hovering %s" % [dd.y, lowest, Vector2(dd.x, dd.z).length(), _across(), fl.pitch_deg, str(sticks._hovering)]
	lines.append(line)


func _restart() -> void:
	_set_sticks(Vector2.ZERO, Vector2.ZERO)
	sticks._roll_dir = 0
	sticks._cruise_mph = -1.0
	sticks._accel_was = 0
	sticks._mph_avg = -1.0
	sticks._cruise_trim = 0.0
	sticks._roll_armed = true
	sticks._level_left = 0.0
	sticks._hovering = false
	sticks._hover_catch = false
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
