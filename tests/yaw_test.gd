extends Node
## Tail-yaw check (a quick tool): with his nose level, up and down, swings the
## right stick fully sideways for 3 s (no left stick) and records his lean
## (bank) and how far he turned. Writes res://tests/yaw_report.txt, then closes.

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
	sticks.invert_pitch = false
	game.wind.enabled = false
	for c in [["nose level", 0.0], ["nose up ~20", 0.3], ["nose down ~20", -0.3]]:
		await _restart()
		if c[1] != 0.0:
			await _hold(Vector2(0, signf(c[1])), Vector2.ZERO, absf(c[1]))
			await _hold(Vector2.ZERO, Vector2.ZERO, 0.5)
		var h0: float = fl.heading_deg
		var line := "YAW right 3 s, %s (nose %+.0f):" % [c[0], fl.pitch_deg]
		var lo := 999.0
		var hi := -999.0
		var t := 0.0
		var mark := 0.0
		while t < 3.0:
			await _hold(Vector2.ZERO, Vector2(1, 0), 0.05)
			t += 0.05
			lo = minf(lo, fl.lean_deg)
			hi = maxf(hi, fl.lean_deg)
			if t >= mark:
				line += " %.1fs lean %+.0f nose %+.0f," % [t, fl.lean_deg, fl.pitch_deg]
				mark += 0.5
		var turned := wrapf(fl.heading_deg - h0, -180.0, 180.0)
		await _hold(Vector2.ZERO, Vector2.ZERO, 2.0)
		line += " | lean %+.0f to %+.0f, turned %+.0f deg; 2 s after letting go: lean %+.0f, heading moved %+.0f more" % [lo, hi, turned, fl.lean_deg, wrapf(fl.heading_deg - h0 - turned, -180.0, 180.0)]
		lines.append(line)
	var f := FileAccess.open("res://tests/yaw_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _hold(l: Vector2, r: Vector2, seconds: float) -> void:
	sticks._left.value = l
	sticks._left.finger = 0 if l != Vector2.ZERO else -99
	sticks._right.value = r
	sticks._right.finger = 1 if r != Vector2.ZERO else -99
	await _wait(seconds)


func _restart() -> void:
	await _hold(Vector2.ZERO, Vector2.ZERO, 0.0)
	sticks._roll_dir = 0
	sticks._cruise_mph = -1.0
	sticks._accel_was = 0
	sticks._mph_avg = -1.0
	sticks._hovering = false
	sticks._level_left = 0.0
	fl.restart()
	await _wait(0.5)


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
