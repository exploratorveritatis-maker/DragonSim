extends Node
## Barrel-roll check (a quick tool, not part of the game): flies touch-stick
## barrel rolls at several Fold Roll Power strengths, flicked and held, and
## measures them. Writes res://tests/roll_report.txt, then closes.

const MPH := 1.46667
const POWERS := [44.0]
const TAIL_TURNS := [1.0, 3.0, 6.0]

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
	# Rolls: a flick (no tail), then with the right stick (tail) held over
	# through the roll and the levelling out, at several Roll Tail Turn
	# strengths, rolling right and left.
	var runs := [[1.0, 0.0, false]]
	for tt in TAIL_TURNS:
		runs.append([1.0, tt, true])
	runs.append([-1.0, TAIL_TURNS[1], true])
	for run in runs:
		var side: float = run[0]
		fl.roll_tail_turn = run[1]
		var held: bool = run[2]
		await _restart()
		var p0: Vector3 = fl.position_ft
		var d0: Vector3 = (fl.velocity * Vector3(1, 0, 1)).normalized()
		var n0: Vector3 = (fl.attitude * fl._fwd_flat * Vector3(1, 0, 1)).normalized()
		var t := 0.0
		while t < 0.12:
			_set_sticks(Vector2(side, 0), Vector2(side, 0))
			await get_tree().process_frame
			t += get_process_delta_time()
		var r_hold := Vector2(side, 0) if held else Vector2.ZERO
		_set_sticks(Vector2.ZERO, r_hold)
		var rolled := 0.0
		var roll_time := 0.0
		var worst_pitch := 0.0
		while (sticks._roll_dir != 0 or sticks._level_left > 0.0) and t < 6.0:
			if sticks._roll_dir != 0:
				rolled = sticks._roll_done
				roll_time = t
			await get_tree().process_frame
			t += get_process_delta_time()
			worst_pitch = maxf(worst_pitch, absf(fl.pitch_deg))
		_set_sticks(Vector2.ZERO, Vector2.ZERO)
		var t_level := t
		var turn_level := -rad_to_deg(d0.signed_angle_to((fl.velocity * Vector3(1, 0, 1)).normalized(), Vector3.UP))
		await _wait(1.0)
		var turn := -rad_to_deg(d0.signed_angle_to((fl.velocity * Vector3(1, 0, 1)).normalized(), Vector3.UP))
		var nose := -rad_to_deg(n0.signed_angle_to((fl.attitude * fl._fwd_flat * Vector3(1, 0, 1)).normalized(), Vector3.UP))
		lines.append("%s %s tail turn %.0f: rolled %3.0f deg in %.2f s, level at %.2f s; path turned %+.0f deg by then, %+.0f deg 1 s later (nose %+.0f); lean %+.0f; nose up/down at most %.0f deg; height %+.0f ft; speed %.0f mph" % ["RIGHT" if side > 0 else "LEFT ", "tail held" if held else "flick    ", fl.roll_tail_turn, rolled, roll_time, t_level, turn_level, turn, nose, fl.lean_deg, worst_pitch, fl.position_ft.y - p0.y, fl.velocity.length() / MPH])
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
