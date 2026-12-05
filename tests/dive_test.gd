extends Node
## Dive-tuck check (a quick tool, not part of the game): noses him down with
## the touch sticks, lets go, and records his nose, wing tuck, flapping and
## speed - with the dive tuck on and off - then pulls out. Game time. Writes
## res://tests/dive_report.txt, then closes.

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
	for amount in [1.0, 0.0]:
		for push_s in [1.3, 2.0]:
			sticks.dive_tuck_amount = amount
			await _restart()
			await _hold(Vector2(0, -1), Vector2.ZERO, push_s)
			var line := "tuck %s, stick down %.2f s then let go:" % ["ON" if amount > 0.0 else "OFF", push_s]
			var y0: float = fl.position_ft.y
			for i in 8:
				await _hold(Vector2.ZERO, Vector2.ZERO, 0.5)
				line += " | %.1fs nose %+.0f, wings %.2f, beat %.2f, %.0f mph" % [0.5 * (i + 1), fl.pitch_deg, _wings(), game.rig._stroke, fl.velocity.length() / MPH]
			line += " || dropped %.0f ft" % (y0 - fl.position_ft.y)
			# Pull out: stick up until his nose is level, then let go.
			var t := 0.0
			while fl.pitch_deg < 0.0 and t < 4.0:
				await _hold(Vector2(0, 1), Vector2.ZERO, 0.05)
				t += 0.05
			var out_mph: float = fl.velocity.length() / MPH
			await _hold(Vector2.ZERO, Vector2.ZERO, 2.0)
			line += " || pulled level in %.1f s at %.0f mph; 2 s later nose %+.0f, wings %.2f, beat %.2f, %.0f mph" % [t, out_mph, fl.pitch_deg, _wings(), game.rig._stroke, fl.velocity.length() / MPH]
			lines.append(line)
	var f := FileAccess.open("res://tests/dive_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


## How tucked his wings are (0 = open, 1 = fully tucked).
func _wings() -> float:
	return clampf((game.rig._wing_l + game.rig._wing_r) * 0.5, 0.0, 1.0)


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
	sticks._cruise_trim = 0.0
	sticks._hovering = false
	sticks._level_left = 0.0
	fl.restart()
	await _wait(1.0)


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
