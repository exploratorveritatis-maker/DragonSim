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
	# A. Right stick sideways, with and without a pull back, level at 50 mph.
	for rv in [Vector2(1.0, 0.0), Vector2(1.0, -0.2), Vector2(1.0, -0.4), Vector2(0.6, -1.0)]:
		_start()
		var row := "A. Right stick (%.1f, %.1f), level at 50 mph: most lean" % [rv.x, rv.y]
		var most := 0.0
		var t := 0.0
		while t < 3.0:
			_hold(Vector2.ZERO, rv, false, true)
			await get_tree().process_frame
			t += minf(get_process_delta_time(), 0.05)
			if absf(fl.lean_deg) > absf(most):
				most = fl.lean_deg
		lines.append(row + " %.0f deg" % most)
	# C. Full pull for 4 s (a steep, slow climb), then from there: push the
	# nose down, roll (left stick sideways) or yaw (right stick sideways), for
	# 2 s each.
	for move in ["push", "roll", "yaw"]:
		_start()
		var t := 0.0
		while t < 4.0:
			_hold(Vector2(0.0, pull), Vector2.ZERO, true, false)
			await get_tree().process_frame
			t += minf(get_process_delta_time(), 0.05)
		var p0: float = fl.pitch_deg
		var l0: float = fl.lean_deg
		var h0: float = fl.heading_deg
		var row := "C. After 4 s full pull (pitch %.0f, speed %.0f mph), %s:" % [p0, fl.velocity.length() / MPH, move]
		t = 0.0
		var next := 0.5
		while t < 2.0:
			if move == "push":
				_hold(Vector2(0.0, -pull), Vector2.ZERO, true, false)
			elif move == "roll":
				_hold(Vector2(1.0, 0.0), Vector2.ZERO, true, false)
			else:
				_hold(Vector2.ZERO, Vector2(1.0, 0.0), false, true)
			await get_tree().process_frame
			t += minf(get_process_delta_time(), 0.05)
			if t >= next:
				next += 0.5
				row += " %.1fs pitch %.0f lean %.0f yaw %+.0f speed %.0f," % [t, fl.pitch_deg, fl.lean_deg, wrapf(fl.heading_deg - h0, -180.0, 180.0), fl.velocity.length() / MPH]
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
