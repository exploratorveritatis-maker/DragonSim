extends Node
## Where does the NaN come from? Drops onto plain ground and onto an island,
## printing every frame for 1.5 s. Writes res://tests/drop_report.txt.

const MPH := 1.46667
var lines: Array[String] = []
var game
var fl
var sticks
var wt


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	fl = game.flight
	sticks = game.sticks
	wt = game.world_terrain
	game.wind.wind_mph = 0.0
	var isl: Dictionary = wt.obstacles[0]
	var ic: Vector2 = isl.center
	for spot in [["plain ground", ic + Vector2(800, 0), wt.height_ft_quick(ic.x + 800, ic.y)], ["island top", ic, float(isl.top)]]:
		fl.restart()
		sticks._hovering = false
		sticks._hover_sinking = false
		sticks._hover_catch = false
		fl.position_ft = Vector3(spot[1].x, spot[2] + 60.0, spot[1].y)
		fl.velocity = Vector3(5.0 * MPH, 0, 0)
		sticks._cruise_mph = 5.0
		var row := "%s (top %.0f):" % [spot[0], spot[2]]
		for k in 45:
			await get_tree().process_frame
			row += " [y%.1f v%.1f g%.0f %s%s]" % [fl.position_ft.y, fl.velocity.y, fl.ground_here_ft, "G" if fl.on_ground else "", "F" if fl.fallen else ""]
		lines.append(row)
	var file := FileAccess.open("res://tests/drop_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
