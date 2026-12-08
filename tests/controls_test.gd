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
	# A. Right stick sideways (the tail) from level flight at 50 mph.
	for amount in [0.6, 1.0]:
		_start()
		var h0: float = fl.heading_deg
		var row := "A. Right stick %.0f%% right, level at 50 mph:" % (amount * 100.0)
		var t := 0.0
		var next := 0.5
		while t < 3.0:
			_hold(Vector2.ZERO, Vector2(amount, 0.0), false, true)
			await get_tree().process_frame
			t += minf(get_process_delta_time(), 0.05)
			if t >= next:
				next += 0.5
				row += " %.1fs lean %.0f turn %+.0f," % [t, fl.lean_deg, wrapf(fl.heading_deg - h0, -180.0, 180.0)]
		lines.append(row)
	# B. A steep dive, then the left stick pulled fully back to pull out.
	for trial in [[60.0, 4.0], [60.0, 6.0], [60.0, 8.0], [100.0, 4.0], [100.0, 6.0], [100.0, 8.0]]:
		var mph: float = trial[0]
		fl.pitch_power = trial[1]
		_start()
		fl.attitude = Basis(Vector3(1, 0, 0), deg_to_rad(60.0))
		fl.velocity = (fl.attitude * Vector3(0, 0, 1)) * mph * MPH
		var y0: float = fl.position_ft.y
		var row := "B. Dive 60 deg at %.0f mph, full pull, Pitch Power %.0f:" % [mph, fl.pitch_power]
		var t := 0.0
		var next := 0.25
		var levelled := -1.0
		while t < 2.5:
			_hold(Vector2(0.0, pull), Vector2.ZERO, true, false)
			await get_tree().process_frame
			t += minf(get_process_delta_time(), 0.05)
			if t >= next:
				next += 0.25
				pass
			if levelled < 0.0 and fl.velocity.y >= 0.0:
				levelled = t
				row += " [PATH LEVEL at %.2f s, %.0f ft lower]" % [t, y0 - fl.position_ft.y]
		lines.append(row)
	fl.pitch_power = 6.0
	# C. Full pull from level for 4 s (a steep climb), then full push for 3 s.
	_start()
	var rowc := "C. Full pull 4 s then full push 3 s, from level at 50 mph:"
	lines.append(rowc)
	var tc := 0.0
	var nextc := 0.0
	while tc < 7.0:
		_hold(Vector2(0.0, pull if tc < 4.0 else -pull), Vector2.ZERO, true, false)
		await get_tree().process_frame
		tc += minf(get_process_delta_time(), 0.05)
		if tc >= nextc:
			nextc += 0.25
			var held := rad_to_deg(asin(clampf(fl._hold_d.y, -1.0, 1.0)))
			lines.append("  %.2f s (%s): pitch %.0f, held %.0f, speed %.0f mph, climb %+.0f ft/s, lean %.0f, aoa %.0f, pitch asked %.2f" % [tc, "pull" if tc < 4.0 else "push", fl.pitch_deg, held, fl.velocity.length() / MPH, fl.velocity.y, fl.lean_deg, fl.angle_of_attack, fl.pen.pitch_work])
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
