extends Node
## Floor wind, base swirls and cliff rolls (a quick tool), on the plateau
## trial with thermals off. Writes res://tests/floor_report.txt.
##   1. Under a canyon's river, away from spires: the river's speed from the
##      floor up to its core, with the floor wind off (as before) and on.
##   2. The swirl round a standing spire's base: which way the air goes in
##      front of the base and beside its two trailing legs.
##   3. The roll in front of a cliff's base: how many low spots along the
##      rivers have one, and the backward air at one of them.
##   4. Cost of a wind look-up near the floor.

const FT := 0.3048
const MPH := 1.46667
var lines: Array[String] = []
var game
var wf
var wt
var ar


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	wf = game.wind
	wt = game.world_terrain
	ar = game.air_rivers
	wf.thermals = false
	ar._read_rivers()
	var tl = wt.trial
	var total: float = ar._lengths[0][ar._lengths[0].size() - 1]
	# --- 1. A spot on the main river with no spire within 700 ft.
	var spot := {}
	for k in range(25, 96):
		var f: Dictionary = ar._frame(0, total * k / 100.0)
		var clear := true
		for sp in tl.spires:
			if (sp.c / FT).distance_to(f.p) < 700.0:
				clear = false
				break
		if clear:
			spot = f
			lines.append("1. Under the main river %d%% along it (core %.0f ft up, river %.0f ft thick):" % [k, f.core - wf._ground_near(f.p.x, f.p.y), 2.0 * f.hh])
			break
	if not spot.is_empty():
		var p: Vector2 = spot.p
		var g: float = wf._ground_near(p.x, p.y)
		var keep_floor: float = wf.floor_wind
		var keep_fric: float = wf.floor_friction_ft
		for pass_i in 2:
			wf.floor_wind = 0.0 if pass_i == 0 else keep_floor
			wf.floor_friction_ft = 0.0 if pass_i == 0 else keep_fric
			var row := "   %s: " % ("before (calm under it)" if pass_i == 0 else "floor wind on")
			for h in [3.0, 10.0, 30.0, 70.0, 150.0, 250.0]:
				var v: Vector3 = wf.river_flow_at(Vector3(p.x, g + h, p.y))
				row += "%.0f ft %.1f mph, " % [h, Vector2(v.x, v.z).length() / MPH]
			var vc: Vector3 = wf.river_flow_at(Vector3(p.x, spot.core, p.y))
			row += "core %.1f mph" % (Vector2(vc.x, vc.z).length() / MPH)
			lines.append(row)
		var info: Array = wf.river_info(Vector3(p.x, g + 30.0, p.y))
		lines.append("   (30 ft up: inside the tunnel itself %.2f, flow share %.2f - the tunnel glow only counts the first)" % [info[5], info[6]])
	# --- 2. A standing spire's base in the river.
	for sp in tl.spires:
		var c: Vector2 = sp.c / FT
		var R: float = sp.base_r / FT if "base_r" in sp else sp.top_r / FT
		var raw0: Vector3 = wf.rivers_at(Vector3(c.x, sp.top_h / FT, c.y))
		if raw0 == Vector3.ZERO:
			continue
		var e0 := Vector2(raw0.x, raw0.z).normalized()
		# (The floor just in front of it - exactly, not the rough patches.)
		var g: float = wf._ground_ft(Vector3(c.x - e0.x * 200.0, 0.0, c.y - e0.y * 200.0))
		var raw: Vector3 = wf.rivers_at(Vector3(c.x - e0.x * 200.0, g + 60.0, c.y - e0.y * 200.0))
		if Vector2(raw.x, raw.z).length() < 8.0 * MPH:
			continue
		# (The radius the wind uses for this post.)
		for post in wf._posts_near(c):
			if post.center.distance_to(c) < 1.0:
				R = post.radius_ft
		var e := Vector2(raw.x, raw.z).normalized()
		var n := Vector2(-e.y, e.x)
		var h0 := clampf(0.3 * R, 8.0, 40.0)
		var ring := R * 1.6
		lines.append("2. Spire base (%.0f ft wide, air arriving %.1f mph near the floor); the swirl's core is %.0f ft up, %.0f ft out from its middle:" % [2.0 * R, Vector2(raw.x, raw.z).length() / MPH, h0, ring])
		var keep: float = wf.base_swirl
		for pass_i in 2:
			wf.base_swirl = 0.0 if pass_i == 0 else keep
			var row := "   %s: " % ("swirl off" if pass_i == 0 else "swirl on ")
			var q: Vector2 = c - e * ring
			var lo: Vector3 = wf.river_flow_at(Vector3(q.x, g + h0 * 0.3, q.y))
			var hi: Vector3 = wf.river_flow_at(Vector3(q.x, g + h0 * 1.7, q.y))
			row += "in front, low: %+.1f mph toward the rock; high: %+.1f mph toward it. " % [Vector2(lo.x, lo.z).dot(e) / MPH, Vector2(hi.x, hi.z).dot(e) / MPH]
			var leg := ring * (1.0 + 2.0 * R * 2.0 / (6.0 * 2.0 * R))
			var b_in: Vector2 = c + e * 4.0 * R + n * (leg - h0)
			var b_out: Vector2 = c + e * 4.0 * R + n * (leg + h0)
			var vin: Vector3 = wf.river_flow_at(Vector3(b_in.x, g + h0, b_in.y))
			var vout: Vector3 = wf.river_flow_at(Vector3(b_out.x, g + h0, b_out.y))
			row += "Beside a leg 2 widths behind: inner side %+.1f ft/s up, outer side %+.1f ft/s up" % [vin.y, vout.y]
			lines.append(row)
		wf.base_swirl = keep
		break
	# --- 3. Cliff rolls along the rivers, 15 ft up.
	var found := 0
	var looked := 0
	var example := ""
	for ri in ar._rivers.size():
		if ar._rivers[ri].get("follows_wind", false):
			continue
		var len_i: float = ar._lengths[ri][ar._lengths[ri].size() - 1]
		var s := 0.0
		while s < len_i:
			var f: Dictionary = ar._frame(ri, s)
			for u in [-0.6, 0.0, 0.6]:
				var pp: Vector3 = ar._place(f, u, 0.0)
				var g2: float = wf._ground_near(pp.x, pp.z)
				var at := Vector3(pp.x, g2 + 15.0, pp.z)
				var flow: Vector3 = wf.rivers_at(at)
				if flow == Vector3.ZERO:
					continue
				looked += 1
				var back: Vector3 = wf._cliff_roll_at(at, g2, Vector3(flow.x, 0.0, flow.z))
				if back != Vector3.ZERO:
					found += 1
					if example == "":
						var sp_flow := Vector2(flow.x, flow.z).length()
						var dirf := Vector2(flow.x, flow.z) / sp_flow
						example = "   e.g. river %d, %.0f ft along: air at 15 ft up was %.1f mph toward the wall, now %+.1f mph toward it, %+.1f ft/s up;" % [ri, s, sp_flow / MPH, (Vector2(flow.x, flow.z) + Vector2(back.x, back.z)).dot(dirf) / MPH, back.y]
						for h in [40.0, 80.0, 150.0]:
							var at2 := Vector3(pp.x, g2 + h, pp.z)
							var b2: Vector3 = wf._cliff_roll_at(at2, g2, Vector3(flow.x, 0.0, flow.z))
							example += " %.0f ft up %+.1f mph," % [h, (Vector2(flow.x, flow.z) + Vector2(b2.x, b2.z)).dot(dirf) / MPH]
			s += 100.0
	lines.append("3. Cliff rolls: %d of %d low spots along the canyon rivers have one" % [found, looked])
	if example != "":
		lines.append(example)
	# --- 4. Cost near the floor (and without each new part).
	var spots: Array[Vector3] = []
	for k in 2000:
		var f: Dictionary = ar._frame(0, total * (0.1 + 0.8 * float(k) / 2000.0))
		var pp: Vector3 = ar._place(f, float(k % 7) / 7.0 - 0.5, 0.0)
		spots.append(Vector3(pp.x, wf._ground_near(pp.x, pp.z) + 20.0, pp.z))
	var keep := [wf.floor_wind, wf.floor_friction_ft, wf.cliff_roll, wf.base_swirl]
	var row4 := "4. wind look-up 20 ft over the canyon floor (microseconds each):"
	for q in spots:
		wf.steady_at(q)
	for case_i in [4, 1, 2, 3, 0]:
		wf.floor_wind = keep[0] if case_i != 1 else 0.0
		wf.floor_friction_ft = keep[1] if case_i != 1 else 0.0
		wf.cliff_roll = keep[2] if case_i != 2 else 0.0
		wf.base_swirl = keep[3] if case_i != 3 else 0.0
		if case_i == 4:
			wf.floor_wind = 0.0
			wf.floor_friction_ft = 0.0
			wf.cliff_roll = 0.0
			wf.base_swirl = 0.0
		var t0 := Time.get_ticks_usec()
		for q in spots:
			wf.steady_at(q)
		row4 += " %s %.1f," % [["all on", "no floor wind", "no cliff roll", "no base swirl", "none of them"][case_i], (Time.get_ticks_usec() - t0) / 2000.0]
	lines.append(row4)
	var file := FileAccess.open("res://tests/floor_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
