extends Node
## Barrel-roll check (a quick tool, not part of the game): flies touch-stick
## barrel rolls at several Fold Roll Power strengths, flicked and held, and
## measures them. Writes res://tests/roll_report.txt, then closes.

const MPH := 1.46667
const POWERS := [44.0]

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
	# Yaw alone (right stick sideways, no roll) for comparison with a roll that
	# also holds the right stick over.
	for yaw_s in [1.25, 2.0]:
		await _restart()
		var d_y: Vector3 = (fl.velocity * Vector3(1, 0, 1)).normalized()
		var ty := 0.0
		while ty < yaw_s:
			_set_sticks(Vector2.ZERO, Vector2(1, 0))
			await get_tree().process_frame
			ty += get_process_delta_time()
		_set_sticks(Vector2.ZERO, Vector2.ZERO)
		var flat_y: Vector3 = (fl.velocity * Vector3(1, 0, 1)).normalized()
		lines.append("yaw only %.2f s: turned %+.0f deg" % [yaw_s, -rad_to_deg(d_y.signed_angle_to(flat_y, Vector3.UP))])
	for power in POWERS:
		fl.fold_roll_power = power
		for held in [false, true]:
			await _restart()
			var p0: Vector3 = fl.position_ft
			var d0: Vector3 = (fl.velocity * Vector3(1, 0, 1)).normalized()
			# Flick: both sticks for 0.12 s. Held: both sticks to start it,
			# then the right stick (tail) stays over until the roll ends.
			var t := 0.0
			while t < 0.12:
				_set_sticks(Vector2(1, 0), Vector2(1, 0))
				await get_tree().process_frame
				t += get_process_delta_time()
			_set_sticks(Vector2.ZERO, Vector2(1, 0) if held else Vector2.ZERO)
			while sticks._roll_dir != 0 and t < 6.0:
				await get_tree().process_frame
				t += get_process_delta_time()
			_set_sticks(Vector2.ZERO, Vector2.ZERO)
			var roll_time := t
			lines.append("   at unfold: lean %+.0f, rolling %.0f deg/s, wing fold %.2f" % [fl.lean_deg, sticks._roll_rate, fl.rig._wing_r - fl.rig._wing_l])
			var rolled: float = sticks._roll_done
			var settle := 0.0
			var worst_lean := 0.0
			var trace := "   after:"
			var next_mark := 0.0
			while settle < 1.0:
				await get_tree().process_frame
				settle += get_process_delta_time()
				worst_lean = maxf(worst_lean, absf(fl.lean_deg))
				if settle >= next_mark:
					trace += " %.1fs %+.0f" % [settle, fl.lean_deg]
					next_mark += 0.1
			lines.append(trace)
			var flat: Vector3 = (fl.velocity * Vector3(1, 0, 1)).normalized()
			var turn := -rad_to_deg(d0.signed_angle_to(flat, Vector3.UP))
			lines.append("power %2.0f %s: rolled %3.0f deg in %.2f s; 1 s later lean %+.0f (swung up to %.0f); turned %+.0f deg; height %+.0f ft; speed %.0f mph" % [power, "yaw held " if held else "flick    ", rolled, roll_time, fl.lean_deg, worst_lean, turn, fl.position_ft.y - p0.y, fl.velocity.length() / MPH])
	var f := FileAccess.open("res://tests/roll_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _restart() -> void:
	_set_sticks(Vector2.ZERO, Vector2.ZERO)
	sticks._roll_dir = 0
	sticks._level_left = 0.0
	sticks._roll_armed = true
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
		t += get_process_delta_time()
