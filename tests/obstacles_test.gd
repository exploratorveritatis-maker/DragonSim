extends Node
## Canyon slots and basins, and the sky obstacles (a quick tool), on the
## plateau trial with no main wind (only the air rivers) unless noted.
## Writes res://tests/obstacles_report.txt and pictures.
##   1. Along the main air river: its width and core speed, slots v basins;
##      how many spires.
##   2. The obstacles: how many; the river's speed through the gaps between
##      valley islands and under an arch, against the open river.
##   3. Bumping: flying into an island's side slowly and fast; landing on
##      an island's top.
##   4. Pictures.

const FT := 0.3048
const MPH := 1.46667
var lines: Array[String] = []
var game
var fl
var sticks
var wf
var wt
var ar
var cam: Camera3D


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	fl = game.flight
	sticks = game.sticks
	wf = game.wind
	wt = game.world_terrain
	ar = game.air_rivers
	wf.wind_mph = 0.0
	wf.thermals = false
	ar._read_rivers()
	# --- 1. Along the main river.
	var total: float = ar._lengths[0][ar._lengths[0].size() - 1]
	var row := "1. Main air river, %.0f ft long: (percent along: width ft, core speed mph)" % total
	for k in range(0, 101, 4):
		var f: Dictionary = ar._frame(0, total * k / 100.0)
		var v: Vector3 = wf.river_flow_at(ar._place(f, 0.0, 0.0))
		row += " %d%%: %.0f, %.1f |" % [k, f.hw * 2.0, Vector2(v.x, v.z).length() / MPH]
	lines.append(row)
	lines.append("   spires: %d in all" % wt.trial.spires.size())
	# --- 2. Obstacles.
	var islands: Array = wt.obstacles.filter(func(o): return o.kind == "island")
	var boxes: Array = wt.obstacles.filter(func(o): return o.kind == "box")
	lines.append("2. %d floating islands, %d arch parts (%d arches)" % [islands.size(), boxes.size(), int(boxes.size() / 3.0)])
	# The valley islands: the river's speed beside each, between it and the
	# river's middle, against the open river at the same distance along.
	for o in islands:
		var c: Vector2 = o.center
		var info: Array = wf.river_info(Vector3(c.x, (float(o.top) + float(o.bottom)) * 0.5, c.y))
		if info[1] != 0:
			continue
		var y: float = (float(o.top) + float(o.bottom)) * 0.5
		var R: float = o.radius
		var raw: Vector3 = wf.rivers_at(Vector3(c.x, y, c.y))
		var e := Vector2(raw.x, raw.z).normalized()
		var n := Vector2(-e.y, e.x)
		var side: Vector2 = c + n * R * 1.25
		var side2: Vector2 = c - n * R * 1.25
		var wake: Vector2 = c + e * R * 3.0
		var v1: Vector3 = wf.river_flow_at(Vector3(side.x, y, side.y))
		var v2: Vector3 = wf.river_flow_at(Vector3(side2.x, y, side2.y))
		var vw: Vector3 = wf.river_flow_at(Vector3(wake.x, y, wake.y))
		lines.append("   valley island %.0f ft wide, %.0f-%.0f ft up: open river %.1f mph; beside it %.1f / %.1f mph; 1.5 widths behind %.1f mph" % [2.0 * R, float(o.bottom) - wt.height_ft_quick(c.x, c.y), float(o.top) - wt.height_ft_quick(c.x, c.y), Vector2(raw.x, raw.z).length() / MPH, Vector2(v1.x, v1.z).length() / MPH, Vector2(v2.x, v2.z).length() / MPH, Vector2(vw.x, vw.z).length() / MPH])
	for b in boxes:
		if b.leg:
			continue
		var c3: Vector3 = b.center
		var h: Vector3 = b.half
		var under := Vector3(c3.x, c3.y - h.y - 60.0, c3.z)
		var raw: Vector3 = wf.rivers_at(under)
		var v: Vector3 = wf.river_flow_at(under)
		lines.append("   arch (gap %.0f ft wide, %.0f ft high): river under its middle %.1f mph (open %.1f mph)" % [h.x * 2.0 - 2.0 * h.z * 2.0, c3.y - h.y - wt.height_ft_quick(c3.x, c3.z), Vector2(v.x, v.z).length() / MPH, Vector2(raw.x, raw.z).length() / MPH])
	# --- 3. Bumping.
	var isl: Dictionary = islands[0]
	var ic: Vector2 = isl.center
	var iy: float = float(isl.top) - (float(isl.top) - float(isl.bottom)) * 0.3
	for mph in [15.0, 60.0]:
		_place(Vector3(ic.x - float(isl.radius) - 120.0, iy, ic.y), Vector2(1, 0), mph)
		var t := 0.0
		while t < 4.0 and not fl.fallen:
			await _wait(0.05)
			t += 0.05
		var d := Vector2(fl.position_ft.x, fl.position_ft.z).distance_to(ic)
		lines.append("3. into an island's side at %.0f mph, %.0f ft below its top: %s; now %.0f ft from its middle (its radius there about %.0f), %.0f ft from its top%s" % [mph, float(isl.top) - iy, "CRASHED (%s, %.0f ft/s)" % [fl.last_landing, fl.last_touchdown_fps] if fl.fallen else "bumped, still flying", d, float(isl.radius) * lerpf(0.15, 1.0, (iy - float(isl.bottom)) / (float(isl.top) - float(isl.bottom))), fl.position_ft.y - float(isl.top), ", on its top" if fl.on_ground else ""])
	_place(Vector3(ic.x, float(isl.top) + 60.0, ic.y), Vector2(1, 0), 5.0)
	var t2 := 0.0
	var trace := ""
	while t2 < 6.0 and not fl.on_ground:
		await _wait(0.05)
		t2 += 0.05
		if int(t2 * 20) % 10 == 0:
			trace += " %.1fs y%.0f" % [t2, fl.position_ft.y]
	lines.append("   (drop: %s)" % trace)
	lines.append("   dropped onto an island's top from 60 ft: %s; feet at %.0f ft, top at %.0f ft, the land below at %.0f ft" % ["standing on it" if fl.on_ground else "not landed", fl.position_ft.y - fl.hips_above_ground_ft, isl.top, wt.height_ft_quick(ic.x, ic.y)])
	# The wind's cost per look-up, round the canyon (with all the posts).
	var t0 := Time.get_ticks_usec()
	for k in 2000:
		var f: Dictionary = ar._frame(0, total * (k % 100) / 100.0)
		wf.steady_at(ar._place(f, float(k % 7) / 7.0 - 0.5, 0.0))
	lines.append("   wind look-up: %.1f microseconds each (in the canyon river)" % ((Time.get_ticks_usec() - t0) / 2000.0))
	# --- 4. Pictures.
	cam = Camera3D.new()
	cam.far = 30000.0
	add_child(cam)
	cam.current = true
	# Inside a slot, looking along the river.
	var best_k := 0
	var narrow := INF
	for k in range(30, 90, 2):
		var f: Dictionary = ar._frame(0, total * k / 100.0)
		if f.hw < narrow:
			narrow = f.hw
			best_k = k
	var fs: Dictionary = ar._frame(0, total * (best_k - 6) / 100.0)
	var fe: Dictionary = ar._frame(0, total * (best_k + 2) / 100.0)
	fl.position_ft = ar._place(fs, 0.0, 0.3)
	cam.position = ar._place(fs, 0.0, 0.3) * FT
	cam.look_at(ar._place(fe, 0.0, 0.0) * FT, Vector3.UP)
	await _wait(4.0)
	_shot("obst_slot")
	# Above a basin.
	var fb: Dictionary = ar._frame(0, total * (best_k - 10) / 100.0)
	var pb: Vector3 = ar._place(fb, 0.0, 0.0)
	cam.position = (pb + Vector3(0, 1600.0, 0) - Vector3(fb.way.x, 0, fb.way.y) * 1200.0) * FT
	cam.look_at(pb * FT, Vector3.UP)
	fl.position_ft = pb + Vector3(0, 1600.0, 0)
	await _wait(4.0)
	_shot("obst_basin")
	# The valley, from beside it.
	var vf: Dictionary = ar._frame(0, total * 0.12)
	var vp: Vector3 = ar._place(vf, 0.0, 0.0)
	var vside := Vector3(-vf.way.y, 0, vf.way.x)
	cam.position = (vp + vside * 2500.0 + Vector3(0, 500.0, 0)) * FT
	cam.look_at(vp * FT, Vector3.UP)
	fl.position_ft = vp + vside * 2500.0 + Vector3(0, 500.0, 0)
	await _wait(4.0)
	_shot("obst_valley")
	var file := FileAccess.open("res://tests/obstacles_report.txt", FileAccess.WRITE)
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
	fl.velocity = Vector3(facing.x, 0.0, facing.y) * mph * MPH + wf.wind_at(p)
	sticks._cruise_mph = mph


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
