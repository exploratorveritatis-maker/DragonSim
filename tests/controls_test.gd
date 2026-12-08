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
	# D. Corkscrews on Tilt steering: both sticks hard right, held for a
	# while, then let go of in different ways. Every 0.25 s: still
	# corkscrewing, how far round, lean, nose.
	var cases := [
		["held 1 s, both let go", 1.0, "both"],
		["held 3 s, both let go", 3.0, "both"],
		["held 2.6 s, right let go, left kept hard right", 2.6, "right"],
	]
	for c in cases:
		_start()
		lines.append("D. Corkscrew %s:" % c[0])
		var t := 0.0
		var next := 0.0
		var ended := -1.0
		while t < float(c[1]) + 4.0:
			var held: bool = t < float(c[1])
			if held:
				_hold(Vector2(1.0, 0.0), Vector2(1.0, 0.0), true, true)
			elif c[2] == "right":
				_hold(Vector2(1.0, 0.0), Vector2.ZERO, true, false)
			else:
				_hold(Vector2.ZERO, Vector2.ZERO, false, false)
			await get_tree().process_frame
			t += minf(get_process_delta_time(), 0.05)
			if ended < 0.0 and t > 0.3 and fl.corkscrew_side == 0:
				ended = t
				lines.append("  -- corkscrew over at %.2f s, %.0f deg round in all" % [t, fl.corkscrew_rolled_deg])
			if t >= next:
				next += 0.25
				lines.append("  %.2f s (%s): corkscrew %d, round %.0f, lean %.0f, nose %.0f, levelling %s" % [t, "held" if held else "let go", fl.corkscrew_side, fl.corkscrew_rolled_deg, fl.lean_deg, fl.pitch_deg, sticks._level_firm])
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
