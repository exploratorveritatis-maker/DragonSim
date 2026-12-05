extends Node
## Air-current streaks on the plateau trial (a quick tool): a steady 12 mph
## west wind; a camera looking at the windward (west) cliff, then the
## sheltered (east) cliff, then down the crack across the wind; pictures of
## the streaks there, and how long each frame's scripts took. Writes
## res://tests/streak_*.png and streak_report.txt.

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
	wf.wind_mph = 12.0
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
	# 1. The west (windward) cliff, from out in front of it, a little off to
	# one side.
	var w0: Vector2 = C + TL.WEST * (R + 160.0) + TL.NORTH * 120.0
	var w1: Vector2 = C + TL.WEST * R
	await _view("streak_windward", Vector3(w0.x, rim - 20.0, w0.y), Vector3(w1.x, rim - 60.0, w1.y))
	# 1b. The same cliff from 2000 ft out, higher up.
	var f0: Vector2 = C + TL.WEST * (R + 610.0) + TL.NORTH * 300.0
	await _view("streak_far", Vector3(f0.x, rim + 60.0, f0.y), Vector3(w1.x, rim - 80.0, w1.y))
	# 2. The east (sheltered) cliff, from out beyond it.
	var e0: Vector2 = C + TL.EAST * (R + 160.0) + TL.NORTH * 120.0
	var e1: Vector2 = C + TL.EAST * R
	await _view("streak_lee", Vector3(e0.x, rim - 20.0, e0.y), Vector3(e1.x, rim - 60.0, e1.y))
	# 3. Along the crack that runs across the wind.
	var xp: PackedVector2Array = tl.cracks[4].pts
	var a: Vector2 = xp[2]
	var b: Vector2 = xp[xp.size() - 3]
	await _view("streak_cross", Vector3(a.x, rim + 40.0, a.y), Vector3(b.x, rim - 150.0, b.y))
	var f := FileAccess.open("res://tests/streak_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _view(name_: String, from: Vector3, at: Vector3) -> void:
	cam.position = from
	cam.look_at(at, Vector3.UP)
	# Let the streaks find the currents, then measure a while.
	await _wait(4.0)
	var total := 0.0
	var frames := 0
	var t := 0.0
	while t < 2.0:
		await get_tree().process_frame
		total += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		frames += 1
		t += minf(get_process_delta_time(), 0.05)
	var shown := 0
	var ws = game.wind_streaks
	for i in ws.count:
		if ws._mm.get_instance_color(i).a > 0.01:
			shown += 1
	lines.append("%s: %d streaks showing; scripts took %.1f ms a frame on average" % [name_, shown, total / maxi(frames, 1)])
	var dist := 0.0
	var alpha := 0.0
	var up := 0.0
	for i in ws.count:
		if ws._mm.get_instance_color(i).a > 0.01:
			dist += ws._pos[i].distance_to(cam.global_position)
			alpha += ws._mm.get_instance_color(i).a
			up += ws._wind[i].y
	shown = maxi(shown, 1)
	lines.append("   average: %.0f ft from the camera, see-through %.2f, rising %.1f ft/s; first at %s, camera at %s" % [dist / shown / FT, alpha / shown, up / shown, str(ws._pos[0]), str(cam.global_position)])
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/%s.png" % name_))


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
