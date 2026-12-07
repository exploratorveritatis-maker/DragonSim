extends Node
## The canyon leg built from a density field (a quick tool). Writes
## res://tests/leg_report.txt and pictures:
##   1. How long the leg took to build, how many triangles, spires and fins.
##   2. The air river along the canyon (mph at its core), and at the dead
##      end: the air climbing the head wall and spilling over the rim.
##   3. An angled fin: which way the air runs beside it, against the river.
##   4. Costs: a wind look-up in the canyon, a check of the body markers;
##      frames per second while flying.
##   5. Pictures: from the start, and from above.

const FT := 0.3048
const MPH := 1.46667
var lines: Array[String] = []
var game
var fl
var wf
var leg


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/canyon_leg.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	leg = game.world_terrain
	# (The test keeps running while the game is paused for the build.)
	process_mode = Node.PROCESS_MODE_ALWAYS
	while leg._task >= 0:
		await get_tree().process_frame
	await _wait(1.0)
	fl = game.flight
	wf = game.wind
	_note("1. Built in %.2f s: %d of %d chunks had rock surface, %d triangles, %d spires and fins (cell %.0f ft)" % [leg.build_seconds, leg.chunks_meshed, leg.chunk_count, leg.triangle_count, leg._feats.size(), leg.cell_ft])
	var kinds := [0, 0, 0]
	for f in leg._feats:
		kinds[int(f.kind)] += 1
	_note("   %d spires, %d straight fins, %d curved fins" % kinds)
	# --- 2. Along the river.
	var river: Dictionary = wf._land_features().rivers[0]
	var row := "2. River core speed along the canyon (ft along: mph):"
	for z in [0.0, 1000.0, 2000.0, 3000.0, 4000.0, 5000.0, 6000.0, 7000.0, 7800.0]:
		var ln: PackedFloat32Array = leg._line(z)
		var w: Vector2 = leg._to_world(ln[0], z)
		var core: float = ln[3] + (ln[4] - ln[3]) * 0.35
		var v: Vector3 = wf.river_flow_at(Vector3(w.x, core, w.y))
		row += " %.0f: %.1f (%.0f ft wide) |" % [z, Vector2(v.x, v.z).length() / MPH, ln[2] * 2.0]
	_note(row)
	var en: Dictionary = river.end
	var at: Vector2 = en.at
	var way: Vector2 = en.way
	row = "   at the dead end (floor %.0f, rim %.0f): up / along (mph) -" % [en.floor_ft, en.rim_ft]
	for case in [[-250.0, 400.0], [-60.0, 400.0], [-40.0, 750.0], [-40.0, 880.0], [100.0, 960.0], [400.0, 960.0], [800.0, 960.0]]:
		var q: Vector2 = at + way * float(case[0])
		var v: Vector3 = wf.river_flow_at(Vector3(q.x, float(case[1]), q.y))
		row += " %.0f ft from the wall at %.0f ft up: %+.1f / %+.1f |" % [case[0], case[1], v.y / MPH, Vector2(v.x, v.z).dot(way) / MPH]
	_note(row)
	# --- 3. An angled straight fin in the river.
	for f in leg._feats:
		if int(f.kind) != 1:
			continue
		var axis: Vector2 = f.axis
		var dir: Vector2 = leg._slope_dir(f.c.y)
		var ang := rad_to_deg(dir.angle_to(axis))
		if absf(absf(ang) - 40.0) > 15.0 or float(f.top) < leg.rim_ft - 200.0:
			continue
		var c: Vector2 = f.c
		var side := Vector2(-axis.y, axis.x)
		var ln: PackedFloat32Array = leg._line(c.y)
		var core: float = ln[3] + (ln[4] - ln[3]) * 0.35
		row = "3. Fin at %.0f deg to the canyon (%.0f ft long): air beside its faces turned (deg from the canyon's way, mph):" % [ang, float(f.half_len) * 2.0]
		for off in [float(f.half_th) + 8.0, float(f.half_th) + 30.0, float(f.half_th) + 80.0, -(float(f.half_th) + 8.0), -(float(f.half_th) + 30.0)]:
			var lp: Vector2 = c + side * off
			var w: Vector2 = leg._to_world(lp.x, lp.y)
			if leg.distance_ft(Vector3(w.x, core, w.y)) < 2.0:
				row += " %.0f ft: in rock |" % off
				continue
			var v: Vector3 = wf.river_flow_at(Vector3(w.x, core, w.y))
			var wd: Vector2 = leg._to_world(dir.x, dir.y) - leg._to_world(0.0, 0.0)
			row += " %+.0f ft: %+.0f deg, %.1f |" % [off, rad_to_deg(wd.angle_to(Vector2(v.x, v.z))), Vector2(v.x, v.z).length() / MPH]
		_note(row)
		break
	# --- 4. Costs.
	var t0 := Time.get_ticks_usec()
	for k in 2000:
		var z := 200.0 + 7500.0 * k / 2000.0
		var ln: PackedFloat32Array = leg._line(z)
		var w: Vector2 = leg._to_world(ln[0] + ln[2] * (float(k % 7) / 7.0 - 0.5), z)
		wf.steady_at(Vector3(w.x, ln[3] + 150.0, w.y))
	_note("4. wind look-up in the canyon, first time at each spot: %.1f microseconds" % ((Time.get_ticks_usec() - t0) / 2000.0))
	t0 = Time.get_ticks_usec()
	for k in 2000:
		var z := 200.0 + 7500.0 * k / 2000.0
		var ln: PackedFloat32Array = leg._line(z)
		var w: Vector2 = leg._to_world(ln[0] + ln[2] * (float(k % 7) / 7.0 - 0.5), z)
		wf.steady_at(Vector3(w.x, ln[3] + 150.0, w.y))
	_note("   the same spots again (the land round them already read): %.1f microseconds" % ((Time.get_ticks_usec() - t0) / 2000.0))
	t0 = Time.get_ticks_usec()
	for k in 2000:
		var z := 200.0 + 7500.0 * k / 2000.0
		var ln: PackedFloat32Array = leg._line(z)
		var w: Vector2 = leg._to_world(ln[0] + ln[2] * (float(k % 7) / 7.0 - 0.5), z)
		wf._around_fins(Vector3(w.x, ln[3] + 150.0, w.y), Vector3(0, 0, 20))
	_note("   of which the fins: %.1f microseconds" % ((Time.get_ticks_usec() - t0) / 2000.0))
	var spots: Array[Vector3] = []
	for k in 2000:
		var z := 200.0 + 7500.0 * k / 2000.0
		var ln: PackedFloat32Array = leg._line(z)
		var w: Vector2 = leg._to_world(ln[0] + ln[2] * (float(k % 7) / 7.0 - 0.5), z)
		spots.append(Vector3(w.x, ln[3] + 150.0, w.y))
	var parts := ""
	for part in ["rivers", "spires", "ground", "shape"]:
		t0 = Time.get_ticks_usec()
		for q in spots:
			match part:
				"rivers":
					wf.rivers_at(q)
				"spires":
					wf._around_spires(q, Vector3(0, 0, 20))
				"ground":
					leg.height_ft_at(q)
				"shape":
					wf.steady_at(q, leg.height_ft_at(q))
		parts += " %s %.1f," % [part, (Time.get_ticks_usec() - t0) / 2000.0]
	_note("   parts (microseconds):%s" % parts)
	t0 = Time.get_ticks_usec()
	for k in 2000:
		var z := 200.0 + 7500.0 * k / 2000.0
		var ln: PackedFloat32Array = leg._line(z)
		var w: Vector2 = leg._to_world(ln[0] + ln[2] * 0.9, z)
		leg.solid_push(Vector3(w.x, ln[3] + 150.0, w.y), 2.0)
	_note("   one rock check near a wall: %.1f microseconds" % ((Time.get_ticks_usec() - t0) / 2000.0))
	t0 = Time.get_ticks_usec()
	for k in 20000:
		var z := 200.0 + 7500.0 * k / 20000.0
		leg._sdf(float(k % 13) * 20.0 - 130.0, 150.0 + float(k % 37) * 20.0, z)
	_note("   one measure of the field (one thread): %.2f microseconds; the build measured %d points in %.2f s on %d threads" % [(Time.get_ticks_usec() - t0) / 20000.0, leg.points_measured, leg.field_seconds, OS.get_processor_count()])
	# Threads: the same 24 chunks built on one thread, then on many.
	leg._results.resize(leg._chunk_list.size())
	var some: Array[int] = []
	for k in leg._chunk_list.size():
		if k % 5 == 0 and some.size() < 24:
			some.append(k)
	t0 = Time.get_ticks_usec()
	for k in some:
		leg._mesh_chunk(k)
	var one := (Time.get_ticks_usec() - t0) / 1e6
	t0 = Time.get_ticks_usec()
	var task := WorkerThreadPool.add_group_task(func(j: int): leg._mesh_chunk(some[j]), some.size(), -1, true)
	WorkerThreadPool.wait_for_group_task_completion(task)
	_note("   24 chunks: %.2f s on one thread, %.2f s on the worker threads" % [one, (Time.get_ticks_usec() - t0) / 1e6])
	# Flying up the canyon for a few seconds (from the start).
	var frames := 0
	var t := 0.0
	var t_start := Time.get_ticks_usec()
	var cam: Camera3D = game.head_cam
	var last_cam := cam.global_position
	var last_fl: Vector3 = fl.position_ft
	var worst_jump := 0.0
	var shot_taken := false
	while t < 6.0:
		await get_tree().process_frame
		frames += 1
		t = (Time.get_ticks_usec() - t_start) / 1e6
		# (How far the camera moved this frame beyond how far he did.)
		if not fl.fallen:
			var jump: float = ((cam.global_position - last_cam) / FT - (fl.position_ft - last_fl)).length()
			worst_jump = maxf(worst_jump, jump)
		last_cam = cam.global_position
		last_fl = fl.position_ft
		if t > 1.5 and not shot_taken:
			shot_taken = true
			_shot("leg_headcam")
	_note("   frame time spent in game code: %.1f ms, in physics: %.1f ms; objects drawn: %d, triangles drawn: %d" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	_note("   flying: %.0f frames per second (on this PC); he's now %s (%s), %.0f mph; the camera's biggest jump in a frame (beyond his own move): %.1f ft" % [frames / t, "fallen" if fl.fallen else "flying", fl.last_hit_part, fl.velocity.length() / MPH, worst_jump])
	# --- Rolling: where the camera sits relative to him, level and rolled
	# onto his side (held there), high in open air.
	if fl.fallen:
		fl.rig.stop_ragdoll()
		fl.fallen = false
	var hcam: Camera3D = game.head_cam
	var rolls := ""
	for roll_deg in [0.0, 80.0, -80.0]:
		var hold := 0.0
		var high := Vector3(fl.position_ft.x, leg.rim_ft + 1500.0, fl.position_ft.z)
		while hold < 1.5:
			fl.position_ft = high
			fl.velocity = Vector3.ZERO
			var heading_basis := Basis(Vector3.UP, 0.0)
			fl.attitude = heading_basis * Basis(Vector3(0, 0, 1), deg_to_rad(roll_deg))
			await get_tree().process_frame
			hold += get_process_delta_time()
		var off: Vector3 = hcam.global_position / FT - fl.position_ft
		rolls += " rolled %.0f deg: camera %.0f ft back, %.0f ft up, %.0f ft to the side |" % [roll_deg, -off.z, off.y, off.x]
	_note("   camera as he rolls (from his middle):%s" % rolls)
	# --- 5. Pictures.
	cam = Camera3D.new()
	cam.far = 30000.0
	add_child(cam)
	cam.current = true
	var s0: PackedFloat32Array = leg._line(0.0)
	var s1: PackedFloat32Array = leg._line(900.0)
	var a: Vector2 = leg._to_world(s0[0], 0.0)
	var b: Vector2 = leg._to_world(s1[0], 900.0)
	fl.position_ft = Vector3(a.x, s0[3] + 200.0, a.y)
	cam.position = Vector3(a.x, s0[3] + 200.0, a.y) * FT
	cam.look_at(Vector3(b.x, s1[3] + 150.0, b.y) * FT, Vector3.UP)
	await _wait(3.0)
	_shot("leg_inside")
	var m: PackedFloat32Array = leg._line(2500.0)
	var mw: Vector2 = leg._to_world(m[0], 2500.0)
	var bw: Vector2 = leg._to_world(m[0], 1200.0)
	fl.position_ft = Vector3(mw.x, leg.rim_ft + 1500.0, mw.y)
	cam.position = Vector3(bw.x, leg.rim_ft + 1100.0, bw.y) * FT
	cam.look_at(Vector3(mw.x, m[3], mw.y) * FT, Vector3.UP)
	await _wait(3.0)
	_shot("leg_above")
	get_tree().quit()


func _note(line: String) -> void:
	lines.append(line)
	print(line)
	var file := FileAccess.open("res://tests/leg_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()


func _shot(file_name: String) -> void:
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/%s.png" % file_name))


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
