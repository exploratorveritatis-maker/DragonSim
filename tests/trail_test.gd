extends Node
## The wing trail (a quick tool): flies a rolling turn and writes
## res://tests/trail_report.txt (wingspan measured, ribbon blocks and
## pieces, frame time) plus a picture, res://tests/trail.png.

const MPH := 1.46667
var lines: Array[String] = []


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	var game = load("res://scenes/trial.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	for i in 10:
		await get_tree().process_frame
	var fl = game.flight
	var sticks = game.sticks
	game.wind.enabled = false
	fl.restart()
	fl.position_ft = Vector3(0.0, 1500.0, 0.0)
	fl.velocity = Vector3(0, 0, 1) * 50.0 * MPH
	fl.attitude = Basis.IDENTITY
	var trail = game.wing_trail
	var t := 0.0
	while t < 6.0:
		# Straight 1 s, then roll right and pull through a turn, then level.
		sticks._left.finger = 0
		sticks._right.finger = 1
		sticks._left.value = Vector2(0.0, -0.8) if (t > 1.0 and t < 4.0) else Vector2.ZERO
		sticks._right.value = Vector2(1.0, 0.0) if (t > 1.0 and t < 1.35) else Vector2.ZERO
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
	var pieces := 0
	for b in trail._blocks:
		if b.mesh != null:
			pieces += b.mesh.surface_get_array_len(0) / 2
	lines.append("Wingspan measured %.1f ft; blocks %d; pieces %d; fps %d" % [trail.wingspan_ft, trail._blocks.size(), pieces, Engine.get_frames_per_second()])
	get_viewport().get_texture().get_image().save_png("res://tests/trail.png")
	var file := FileAccess.open("res://tests/trail_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()
