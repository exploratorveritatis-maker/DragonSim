extends Node
## The stick layouts, tried high in open air with no wind (a quick tool).
## Writes res://tests/controls_report.txt: for each layout, what each stick
## move does to him - speed, climb, lean, heading.

const MPH := 1.46667
var lines: Array[String] = []
var game
var fl
var sticks


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	fl = game.flight
	sticks = game.sticks
	game.wind.enabled = false
	# Tilt steering, three things you reported:
	sticks.stick_layout = 0
	var pull := -1.0 if sticks.invert_pitch else 1.0   # left stick y for nose up
	# E. Tilt steering, direct. Each: what the sticks do, then every 0.5 s
	# lean, nose, heading turned, climb (ft/s) and speed.
	# Each step: seconds, left stick, right stick (INF = thumb off).
	var off := Vector2.INF
	var plans := [
		["right stick full right 0.8 s, then let go 0.8 s", [[0.8, off, Vector2(1, 0)], [0.8, off, off]]],
		["roll right 0.4 s, then let go of roll and pull fully back (left) 2 s, then let go of all 1 s", [[0.4, off, Vector2(1, 0)], [2.0, Vector2(0, pull), off], [1.0, off, off]]],
		["roll right and pull together 2 s", [[2.0, Vector2(0, pull), Vector2(1, 0)]]],
		["left stick full right (tail) 1.5 s", [[1.5, Vector2(1, 0), off]]],
	]
	for plan in plans:
		_start()
		var h0: float = fl.heading_deg
		var row := "E. %s:" % plan[0]
		var t := 0.0
		var next := 0.1
		var end := 0.0
		for step in plan[1]:
			end += float(step[0])
			while t < end:
				var lv: Vector2 = step[1]
				var rv: Vector2 = step[2]
				_hold(Vector2.ZERO if lv == off else lv, Vector2.ZERO if rv == off else rv, lv != off, rv != off)
				await get_tree().process_frame
				t += minf(get_process_delta_time(), 0.05)
				if t >= next:
					next += 0.1
					row += " %.1fs L%.0f N%.0f H%+.0f," % [t, fl.lean_deg, fl.pitch_deg, wrapf(fl.heading_deg - h0, -180.0, 180.0)]
		lines.append(row)
	var file := FileAccess.open("res://tests/controls_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()


func _start() -> void:
	if fl.fallen:
		fl.rig.stop_ragdoll()
		fl.fallen = false
	fl.restart()
	sticks._hovering = false
	sticks._hover_sinking = false
	sticks._hover_catch = false
	sticks._left.let_go()
	sticks._right.let_go()
	fl.position_ft = Vector3(0.0, 4000.0, 0.0)
	fl.velocity = Vector3(0, 0, 1) * 50.0 * MPH
	fl.attitude = Basis.IDENTITY
	fl.spin = Vector3.ZERO


func _hold(lv: Vector2, rv: Vector2, use_l: bool, use_r: bool) -> void:
	if use_l:
		sticks._left.finger = 0
		sticks._left.value = lv
	else:
		sticks._left.let_go()
	if use_r:
		sticks._right.finger = 1
		sticks._right.value = rv
	else:
		sticks._right.let_go()


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
