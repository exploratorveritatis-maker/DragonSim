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
	var plans := [
		["full pull from level 1.2 s, then let go 1 s", [[1.2, Vector2(0.0, pull)], [1.0, Vector2.INF]]],
		["roll full right 0.8 s, then let go 1 s", [[0.8, Vector2(1.0, 0.0)], [1.0, Vector2.INF]]],
	]
	for plan in plans:
		sticks.full_corners = not String(plan[0]).begins_with("OLD")
		_start()
		var h0: float = fl.heading_deg
		var row := "E. %s:" % plan[0]
		var t := 0.0
		var next := 0.1
		var end := 0.0
		for step in plan[1]:
			end += float(step[0])
			while t < end:
				var v: Vector2 = step[1]
				if v == Vector2.INF:
					_hold(Vector2.ZERO, Vector2.ZERO, false, false)
				else:
					_hold(v, Vector2.ZERO, true, false)
				await get_tree().process_frame
				t += minf(get_process_delta_time(), 0.05)
				if t >= next:
					next += 0.1
					row += " %.1fs lean %.0f nose %.0f turned %+.0f climb %+.0f speed %.0f," % [t, fl.lean_deg, fl.pitch_deg, wrapf(fl.heading_deg - h0, -180.0, 180.0), fl.velocity.y, fl.velocity.length() / MPH]
		lines.append(row)
	# G. The tail: right stick full right 1.5 s, level at 50 mph.
	_start()
	var hg: float = fl.heading_deg
	var rowg := "G. Right stick full right 1.5 s:"
	var tg := 0.0
	var nextg := 0.25
	while tg < 1.5:
		_hold(Vector2.ZERO, Vector2(1.0, 0.0), false, true)
		await get_tree().process_frame
		tg += minf(get_process_delta_time(), 0.05)
		if tg >= nextg:
			nextg += 0.25
			rowg += " %.2fs turned %+.0f lean %.0f nose-vs-path %+.0f," % [tg, wrapf(fl.heading_deg - hg, -180.0, 180.0), fl.lean_deg, fl.angle_of_attack]
	lines.append(rowg)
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
