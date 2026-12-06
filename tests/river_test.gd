extends Node
## Air rivers check (a quick tool), on the plateau trial with no main wind
## (only the rivers blow). Writes res://tests/river_report.txt and pictures.
##   1. The rivers: how long, where they start and end, core heights.
##   2. The main river's shape part way up the crack: speed across it and up
##      through it.
##   3. Riding: flying 40 mph along the core, against it, and beside it -
##      ground speed and distance covered in 5 seconds.
##   4. Cost of drawing them, and pictures.

const FT := 0.3048
const MPH := 1.46667
var lines: Array[String] = []
var game
var fl
var sticks
var wf


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	fl = game.flight
	sticks = game.sticks
	wf = game.wind
	wf.wind_mph = 0.0
	wf.thermals = false
	var rivers: Array = wf._land_features().get("rivers", [])
	lines.append("1. %d air rivers:" % rivers.size())
	var ar = game.air_rivers
	ar._read_rivers()
	for ri in rivers.size():
		var r: Dictionary = rivers[ri]
		var n: int = r.pts.size()
		lines.append("   river %d: %d points, %.0f ft long; core %.0f ft up at its start, %.0f ft at its end; %.0f ft wide, %.0f ft tall at its middle; core speed %.0f mph at its middle" % [ri, n, ar._lengths[ri][n - 1], r.core_ft[0], r.core_ft[n - 1], r.half_width_ft[int(n / 2.0)] * 2.0, r.half_height_ft[int(n / 2.0)] * 2.0, r.speed_mph[int(n / 2.0)]])
	# --- 2. Shape across and up, 40% up the main river.
	var total: float = ar._lengths[0][ar._lengths[0].size() - 1]
	var f: Dictionary = ar._frame(0, total * 0.4)
	var row := "2. Main river 40%% along (core %.0f ft up, %.0f ft wide, %.0f ft tall): speed across (mph):" % [f.core, f.hw * 2.0, f.hh * 2.0]
	for u in [-1.2, -0.9, -0.7, -0.5, 0.0, 0.5, 0.7, 0.9, 1.2]:
		var p: Vector3 = ar._place(f, u, 0.0)
		row += " %+.1f: %.1f," % [u, wf.wind_at(p).length() / MPH]
	lines.append(row)
	row = "   speed up through it (mph):"
	for v in [-1.2, -0.9, -0.5, 0.0, 0.5, 0.9, 1.2]:
		var p: Vector3 = ar._place(f, 0.0, v)
		row += " %+.1f: %.1f," % [v, wf.wind_at(p).length() / MPH]
	lines.append(row)
	# --- 3. Riding.
	f = ar._frame(0, total * 0.45)
	for ride in [["along the core", 0.0, 1.0], ["against the core", 0.0, -1.0], ["beside it (outside its edge)", 1.3, 1.0]]:
		var p: Vector3 = ar._place(f, ride[1], 0.0)
		var way: Vector2 = f.way * ride[2]
		_place(p, way, 40.0)
		await _wait(0.5)
		var start: Vector3 = fl.position_ft
		var ground := 0.0
		var air := 0.0
		var t := 0.0
		while t < 5.0:
			await _wait(0.1)
			t += 0.1
			ground += Vector2(fl.velocity.x, fl.velocity.z).length()
			air += fl.air_velocity.length()
		lines.append("3. Flying %s: airspeed %.0f mph, ground speed %.0f mph, %.0f ft covered in 5 s" % [ride[0], air / 50.0 / MPH, ground / 50.0 / MPH, Vector2(fl.position_ft.x - start.x, fl.position_ft.z - start.z).length()])
	# --- 4. Cost and pictures.
	var cam := Camera3D.new()
	cam.far = 20000.0
	add_child(cam)
	cam.current = true
	var f2: Dictionary = ar._frame(0, total * 0.35)
	var look: Dictionary = ar._frame(0, total * 0.55)
	var eye: Vector3 = ar._place(f2, 0.0, 0.6)
	cam.position = eye * FT
	cam.look_at(ar._place(look, 0.0, 0.0) * FT, Vector3.UP)
	await _wait(6.0)
	# The graphics chip's time per frame, inside the tunnel, with the tunnels
	# on and off.
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var gpu := []
	for on in [true, false]:
		for t in ar._tunnel_nodes:
			t.visible = on
		ar.set_process(false)
		await _wait(1.0)
		var sum := 0.0
		for k in 30:
			await get_tree().process_frame
			sum += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		gpu.append(sum / 30.0)
	ar.set_process(true)
	lines.append("4. graphics chip time per frame inside the main tunnel: %.2f ms with tunnels, %.2f ms without (difference %.2f ms)" % [gpu[0], gpu[1], gpu[0] - gpu[1]])
	await _wait(1.0)
	var cost := 0.0
	for k in 10:
		var t0 := Time.get_ticks_usec()
		ar._process(0.016)
		cost += (Time.get_ticks_usec() - t0) / 1000.0
	lines.append("   %d streaks showing; one script update %.2f ms on average" % [ar._streaks.size(), cost / 10.0])
	_shot("river_inside")
	# From high over the hub, looking down the rivers.
	var hub: Vector2 = game.world_terrain.trial.center / FT
	cam.position = Vector3(hub.x + 1500.0, game.world_terrain.trial.rim / FT + 2500.0, hub.y - 1500.0) * FT
	cam.look_at(Vector3(hub.x, game.world_terrain.trial.rim / FT - 400.0, hub.y) * FT, Vector3.UP)
	await _wait(6.0)
	_shot("river_above")
	# From the rim, looking along the canyon.
	var f3: Dictionary = ar._frame(0, total * 0.5)
	var side3 := Vector2(-f3.way.y, f3.way.x)
	var rim_p: Vector2 = f3.p + side3 * f3.hw * 1.6
	cam.position = Vector3(rim_p.x, game.world_terrain.trial.rim / FT + 150.0, rim_p.y) * FT
	cam.look_at(ar._place(ar._frame(0, total * 0.7), 0.0, 0.0) * FT, Vector3.UP)
	await _wait(4.0)
	_shot("river_rim")
	var file := FileAccess.open("res://tests/river_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()


func _shot(file_name: String) -> void:
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/%s.png" % file_name))


func _place(p: Vector3, facing: Vector2, mph: float) -> void:
	fl.restart()
	sticks._hovering = false
	sticks._hover_sinking = false
	sticks._hover_catch = false
	fl.position_ft = p
	facing = facing.normalized()
	fl.attitude = Basis(Vector3.UP, atan2(facing.x, facing.y))
	# (Through the air at this speed, plus the air's own movement there.)
	fl.velocity = Vector3(facing.x, 0.0, facing.y) * mph * MPH + wf.wind_at(p)
	sticks._cruise_mph = mph


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
