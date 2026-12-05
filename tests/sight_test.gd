extends Node
## Air sight check (a quick tool): on the plateau trial, a steady 10 mph
## west wind; pictures from a few places after the glows have filled in,
## how many glow, and how long the scripts take a frame. Writes
## res://tests/sight_*.png and sight_report.txt.

const FT := 0.3048
const TL := preload("res://scripts/trial_land.gd")
var lines: Array[String] = []
var game
var cam: Camera3D


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	var wf = game.wind
	var tl = game.world_terrain.trial
	wf.wind_mph = 10.0
	wf.direction_wander_deg = 0.0
	wf.strength_wander = 0.0
	wf.wind_from_deg = 45.0
	cam = Camera3D.new()
	cam.far = 12000.0
	add_child(cam)
	cam.current = true
	var C: Vector2 = tl.center
	var R: float = tl.radius
	var rim: float = tl.rim
	# 1. From the start, looking down the canyon (as the game begins).
	await _view("sight_start", Vector3(0, rim + 40.0, -60.0), Vector3(C.x, rim - 100.0, C.y + 600.0))
	# 2. High over the plateau's west side, looking east across it.
	var a: Vector2 = C + TL.WEST * (R + 1200.0)
	await _view("sight_plateau", Vector3(a.x, rim + 500.0, a.y), Vector3(C.x, rim, C.y))
	# 3. From the plateau's edge out over the valley and lake.
	var b: Vector2 = C + TL.SW * (R - 200.0)
	await _view("sight_valley", Vector3(b.x, rim + 250.0, b.y), Vector3(tl.lake_center.x, 100.0, tl.lake_center.y))
	var f := FileAccess.open("res://tests/sight_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _view(name_: String, from: Vector3, at: Vector3) -> void:
	cam.position = from
	cam.look_at(at, Vector3.UP)
	await _wait(8.0)
	var total := 0.0
	var frames := 0
	var t := 0.0
	while t < 2.0:
		await get_tree().process_frame
		total += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		frames += 1
		t += minf(get_process_delta_time(), 0.05)
	var s = game.air_sight
	lines.append("%s: %d of %d spots checked glow (%d drawn); scripts %.1f ms a frame" % [name_, s._glowing.size(), s._spots.size(), s._mm.visible_instance_count, total / maxi(frames, 1)])
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/%s.png" % name_))


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
