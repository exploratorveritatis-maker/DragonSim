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
	# A hard turn on Wings and tail: rudder and roll both pushed 80% right
	# (and the left stick pushed up halfway after a second), every quarter second.
	sticks.stick_layout = 1
	_start()
	var row := "Hard right turn (left x 0.8, right x 0.8):"
	lines.append(row)
	var t := 0.0
	var next := 0.0
	while t < 5.0:
		_hold(Vector2(0.8, 0.5 if t > 1.0 else 0.0), Vector2(0.8, 0.0), true, true)
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
		if t >= next:
			next += 0.25
			lines.append("  %.2f s: corkscrew %d, lean %.0f, climb %.0f, left stick up %.2f, pitch used %.2f" % [t, fl.corkscrew_side, fl.lean_deg, fl.pitch_deg, 0.5 if t > 1.0 else 0.0, fl.pen.direct_pitch])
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
