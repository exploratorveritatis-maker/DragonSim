extends Node
## Boost gates and lift arrows on the sky test (a quick tool): flies him
## straight through the spire pair's gate and into the first lift arrow, and
## writes res://tests/pads_report.txt (speed and height every 0.1 s).

const MPH := 1.46667
var lines: Array[String] = []


func _ready() -> void:
	var game = load("res://scenes/sky_test.tscn").instantiate()
	add_child(game)
	var solver = game.air_solver
	while not solver.done:
		await get_tree().process_frame
	var land = game.world_terrain
	var fl = game.flight
	var pads = game.boost_pads
	var fwd: Vector3 = land.to_world_dir(Vector3(0, 0, 1))
	for run in [["gate in the spire pair's gap", Vector3(0, 180, 1700)], ["lift arrow behind the lone spire", Vector3(0, 200, 1150)]]:
		var start: Vector3 = run[1]
		fl.position_ft = Vector3(land.to_world_dir(Vector3(start.x, 0, start.z))) + Vector3(0, start.y, 0)
		fl.velocity = fwd * 60.0 * MPH
		fl.attitude = Basis.IDENTITY
		var b0: int = pads.boosts_fired
		var l0: int = pads.lifts_fired
		var row := "%s:" % run[0]
		var t := 0.0
		var next := 0.0
		while t < 3.0:
			await get_tree().process_frame
			t += get_process_delta_time()
			if t >= next:
				next += 0.1
				var local: Vector3 = land.to_local_ft(fl.position_ft)
				row += " %.1fs ahead %.0f height %.0f speed %.0f mph%s%s," % [t, local.z, fl.position_ft.y, fl.velocity.length() / MPH, " BOOST" if pads.boosts_fired > b0 else "", " LIFT" if pads.lifts_fired > l0 else ""]
				b0 = pads.boosts_fired
				l0 = pads.lifts_fired
		lines.append(row)
	var file := FileAccess.open("res://tests/pads_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()
