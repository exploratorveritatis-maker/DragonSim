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
	# Rolling: how far he leans after half a second, one second and a half.
	for layout in [1, 2]:
		sticks.stick_layout = layout
		for push in [0.3, 0.6, 1.0]:
			_start()
			await _wait(2.0)
			var t := 0.0
			var marks := ""
			var next := 0.5
			while t < 1.5 and not fl.fallen:
				if layout == 1:
					_hold(Vector2.ZERO, Vector2(push, 0), false, true)
				else:
					_hold(Vector2(0, -push), Vector2(0, push), true, true)
				await get_tree().process_frame
				t += minf(get_process_delta_time(), 0.05)
				if t >= next:
					marks += " %.1f s: %+.0f deg," % [next, fl.lean_deg]
					next += 0.5
			lines.append("%s, roll stick %.0f%% out: lean after%s" % [sticks.LAYOUT_NAMES[layout], push * 100.0, marks])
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
