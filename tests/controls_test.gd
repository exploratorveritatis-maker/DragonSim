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
	# One stick per wing: the moves it should make, each held 1.5 s.
	sticks.stick_layout = 2
	var moves: Array = [
		["(Wings and tail) right stick 60% right (roll), 3 s", Vector2.ZERO, Vector2(0.6, 0), false, true, 1],
		["(Wings and tail) left stick 60% right (rudder), 3 s", Vector2(0.6, 0), Vector2.ZERO, true, false, 1],
		["(Wings and tail) right stick down and right (pivot), 3 s", Vector2.ZERO, Vector2(0.7, -0.7), false, true, 1],
	]
	var _unused: Array = [
		["right stick out, left held centred (flare the right wing: pivot right?)", Vector2.ZERO, Vector2(0.9, 0), true, true],
		["left stick out, right held centred (flare the left wing: pivot left?)", Vector2(-0.9, 0), Vector2.ZERO, true, true],
		["right stick in (tuck the right wing: roll right)", Vector2.ZERO, Vector2(-0.9, 0), true, true],
		["roll right then both pulled (a banked turn)", Vector2(0, -0.8), Vector2(0, -0.2), true, true],
		["left in + right out (both right)", Vector2(0.8, 0), Vector2(0.8, 0), true, true],
	]
	for mv in moves:
		_start()
		await _wait(2.0)
		var v0: Vector3 = fl.velocity
		var h0: float = fl.heading_deg
		var y0: float = fl.position_ft.y
		sticks.stick_layout = mv[5] if mv.size() > 5 else 2
		var t := 0.0
		while t < (3.0 if mv.size() > 5 else 1.5) and not fl.fallen:
			_hold(mv[1], mv[2], mv[3], mv[4])
			await get_tree().process_frame
			t += minf(get_process_delta_time(), 0.05)
		lines.append("  %s: speed %.0f -> %.0f mph, height %+.0f ft, lean %+.0f deg, heading %+.0f deg, nose %+.0f deg" % [mv[0], v0.length() / MPH, fl.velocity.length() / MPH, fl.position_ft.y - y0, fl.lean_deg, wrapf(fl.heading_deg - h0, -180.0, 180.0), fl.pitch_deg])
		sticks._left.let_go()
		sticks._right.let_go()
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
