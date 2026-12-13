extends Node
## The solved air on the sky test (a quick tool). Waits for the air to be
## solved, then writes res://tests/air_report.txt: how long the solve took,
## and the air at spots round each obstacle (speed along the wind in mph,
## sideways mph, rising ft/s) - as solved (real) and with the Boost Gain -
## plus a picture, res://tests/air.png.

const MPH := 1.46667
var lines: Array[String] = []

# name, local spot (feet: right, up, ahead)
const SPOTS := [
	["plain wind, before everything", Vector3(0, 200, 300)],
	["lone spire: just in front", Vector3(0, 200, 800)],
	["lone spire: at its side", Vector3(105, 200, 900)],
	["lone spire: just behind", Vector3(0, 200, 1000)],
	["lone spire: 300 ft behind", Vector3(0, 200, 1200)],
	["spire pair: in the gap", Vector3(0, 200, 1900)],
	["spire pair: outside them", Vector3(250, 200, 1900)],
	["ridge: in the notch", Vector3(-160, 140, 2900)],
	["ridge: just over its top", Vector3(300, 310, 2900)],
	["ridge: in front, low", Vector3(300, 150, 2780)],
	["ridge: behind it, low", Vector3(300, 150, 3020)],
	["island: under it", Vector3(250, 300, 3800)],
	["island: over it", Vector3(250, 540, 3800)],
	["mountain: windward slope", Vector3(-450, 260, 4300)],
	["mountain: lee side", Vector3(-450, 260, 5100)],
	["cluster: between spires", Vector3(490, 150, 5230)],
]


func _ready() -> void:
	var game = load("res://scenes/sky_test.tscn").instantiate()
	add_child(game)
	var solver = game.air_solver
	while not solver.done:
		await get_tree().process_frame
	lines.append("Solved: %d x %d x %d cells of %d ft in %.1f s (fps while solving on this PC: see the log)" % [solver.dims.x, solver.dims.y, solver.dims.z, int(solver.cell_ft), solver.solve_seconds])
	var land = game.world_terrain
	var wind = game.wind
	var plain_dir: Vector3 = wind._main_full().normalized()
	for gains in [[1.0, 1.0], [solver.boost_gain, solver.wake_gain]]:
		var keep := [solver.boost_gain, solver.wake_gain]
		solver.boost_gain = gains[0]
		solver.wake_gain = gains[1]
		lines.append("--- Boost Gain %.1f, Wake Gain %.1f ---" % [gains[0], gains[1]])
		for s in SPOTS:
			var w: Vector3 = land.to_world_dir(Vector3.ZERO)
			var local: Vector3 = s[1]
			var world: Vector3 = Vector3(land.to_world_dir(Vector3(local.x, 0, local.z))) + Vector3(0, local.y, 0)
			var v: Vector4 = wind.steady_at(world)
			var v3 := Vector3(v.x, v.y, v.z)
			var along := v3.dot(plain_dir)
			var side := (v3 - plain_dir * along - Vector3(0, v3.y, 0)).length()
			lines.append("  %-30s along %5.1f mph, sideways %4.1f mph, rising %+5.1f ft/s (plain wind here %4.1f mph)" % [s[0], along / MPH, side / MPH, v3.y, v.w / MPH])
		solver.boost_gain = keep[0]
		solver.wake_gain = keep[1]
	for i in 240:
		game.flight.position_ft = game.flight.position_ft
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://tests/air.png")
	var file := FileAccess.open("res://tests/air_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()
