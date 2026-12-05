extends Node
## Accelerator speed-holding check (a quick tool): for several settings, flies
## a full push for 2 s from 50 mph, lets go, and records how well he keeps the
## speed over the next 8 s. Writes res://tests/press_report.txt, then closes.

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
	# [gain, settle, settle within, smoothing, damping]
	for cfg in [[0.05, 0.01, 3.0, 3.0, 0.0], [0.05, 0.01, 3.0, 3.0, 0.03], [0.05, 0.01, 3.0, 3.0, 0.06], [0.08, 0.01, 3.0, 3.0, 0.06], [0.05, 0.01, 3.0, 5.0, 0.1]]:
		sticks.cruise_gain = cfg[0]
		sticks.cruise_settle = cfg[1]
		sticks.cruise_settle_within_mph = cfg[2]
		sticks.cruise_smoothing = cfg[3]
		sticks.cruise_damping = cfg[4]
		for push_s in [2.0, 0.0]:
			_set_sticks(Vector2.ZERO, Vector2.ZERO)
			sticks._roll_dir = 0
			sticks._cruise_mph = -1.0
			sticks._accel_was = 0
			sticks._mph_avg = -1.0
			sticks._cruise_trim = 0.0
			sticks._hovering = false
			fl.restart()
			await _wait(0.3)
			var t := 0.0
			while t < push_s:
				_set_sticks(Vector2.ZERO, Vector2(0, 1))
				t += await _step()
			_set_sticks(Vector2.ZERO, Vector2.ZERO)
			await _step()
			var kept: float = sticks._cruise_mph
			var lo := 999.0
			var hi := 0.0
			var sum := 0.0
			var n := 0
			var tr := ""
			t = 0.0
			var mark := 0.0
			while t < 8.0:
				t += await _step()
				var v: float = fl.velocity.length() / MPH
				lo = minf(lo, v)
				hi = maxf(hi, v)
				sum += (v - kept) * (v - kept)
				n += 1
				if t >= mark:
					tr += " %.0f" % v
					mark += 1.0
			lines.append("gain %.3f settle %.3f within %.0f smooth %.1f damp %.2f, %s: kept %.1f, then %.1f to %.1f (typically %.1f off); each second:%s" % [cfg[0], cfg[1], cfg[2], cfg[3], cfg[4], "after full push" if push_s > 0.0 else "no push", kept, lo, hi, sqrt(sum / maxf(n, 1)), tr])
	var f := FileAccess.open("res://tests/press_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _step() -> float:
	await get_tree().process_frame
	return minf(get_process_delta_time(), 0.05)


func _set_sticks(l: Vector2, r: Vector2) -> void:
	sticks.invert_pitch = false
	sticks._left.value = l
	sticks._left.finger = 0 if l != Vector2.ZERO else -99
	sticks._right.value = r
	sticks._right.finger = 1 if r != Vector2.ZERO else -99


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
