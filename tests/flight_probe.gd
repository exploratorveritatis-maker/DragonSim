extends Node3D
## Flight probe (a quick tool for checking one move at a time; not part of the
## game). Flies the dragon through the moves in _probe(), prints a trace, writes
## res://tests/flight_probe_report.txt and closes. Much faster than the full
## self-test.

var rig: DragonRig
var fpen
var fl
var lines: Array[String] = []
const MPH := 1.46667


func _ready() -> void:
	rig = DragonRig.new()
	add_child(rig)
	for i in 2:
		await get_tree().process_frame
	fpen = preload("res://scripts/pen_controls.gd").new()
	fpen.rig = rig
	add_child(fpen)
	fpen.set_process(false)
	fl = preload("res://scripts/flight.gd").new()
	fl.rig = rig
	fl.pen = fpen
	add_child(fl)
	fl.set_process(false)
	fpen.begin()
	fl.begin()
	fpen.flight_active = true
	_probe()
	var f := FileAccess.open("res://tests/flight_probe_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _probe() -> void:
	for c in []:
		fl.hold_max_bank = c[4]
		fl.restart()
		fl.velocity = fl._fwd_flat * c[0] * MPH
		_pen(true, c[1], Vector2.ZERO, Vector2(c[2], 0))
		var tr := "TURN from %d mph, pressure %.2f, tilt %.1f, max bank %d: " % [int(c[0]), c[1], c[2], int(c[4])]
		var y0: float = fl.position_ft.y
		for i in int(c[3] * 60.0):
			_step()
			if (i + 1) % 15 == 0:
				tr += _row(i, y0)
		_pen(true, c[1], Vector2.ZERO, Vector2.ZERO)
		tr += " | LET GO: "
		for i in 120:
			_step()
			if (i + 1) % 30 == 0:
				tr += _row(i, y0)
		lines.append(tr)
	fl.hold_max_bank = 70.0


	# Standing on slopes: 8 spots on the mountain, facing 4 ways, level
	# (follow 0) and along the slope (follow 1). Body pitch/lean vs the
	# ground's slope over 10 ft, and how far each hand and the lowest hind
	# foot are above the ground under them (flat ground: hands ~0.4-0.6 ft,
	# feet 0.3 ft).
	fl.restart()
	fl.position_ft.y = fl.ground_height_ft + fl.hips_above_ground_ft
	fl.velocity = Vector3.ZERO
	fl.on_ground = true
	fl._ground_face = 0.0
	fl._takeoff_ready = true
	_pen(true, 0.001, Vector2.ZERO, Vector2.ZERO)
	for i in 120:
		_step()
	var dsk: Skeleton3D = rig.skeleton
	var dh: Vector3 = (dsk.global_transform * dsk.get_bone_global_pose(rig._bone_named("l_hand")).origin) / 0.3048
	lines.append("  (diagnostic, flat ground: l_hand %.2f ft up; rig ground %.2f run %.2f brake %.2f reach %.2f flap %.3f; wings L %.2f R %.2f ext %.2f/%.2f twist %.1f/%.1f sweep %.1f/%.1f; breath %.2f/%.2f; look %.1f/%.1f; follow %.0f)" % [dh.y - fl.ground_height_ft, rig._ground, rig._run, rig._brake, rig._reach, rig.flap_pressure, rig.wing_left, rig.wing_right, rig.wing_extend_left, rig.wing_extend_right, rig.wing_twist_left, rig.wing_twist_right, rig.wing_sweep_left, rig.wing_sweep_right, rig.breath_inhale_weight, rig.breath_exhale_weight, rig.look_yaw_target, rig.look_pitch_target, rig.wing_follow_speed])
	var chain := ""
	var bi: int = rig._bone_named("l_hand")
	while bi >= 0:
		var gp: Vector3 = dsk.get_bone_global_pose(bi).origin
		chain += "%s(%.2f,%.2f,%.2f r%s) " % [dsk.get_bone_name(bi), gp.x, gp.y, gp.z, str(dsk.get_bone_pose_rotation(bi)).replace(" ", "")]
		bi = dsk.get_bone_parent(bi)
	lines.append("  chain: " + chain)
	lines.append("  skeleton scale %s, rig basis %s" % [str(dsk.global_transform.basis.get_scale()), str(rig.global_transform.basis.get_euler())])
	var wt = preload("res://scripts/world_terrain.gd").new()
	add_child(wt)
	wt.build(null)
	var peak := Vector3.ZERO
	var peak_h := -1.0
	for gx in range(-13000, 13001, 500):
		for gz in range(-13000, 13001, 500):
			var hh: float = wt.height_ft_at(Vector3(gx, 0, gz))
			if hh > peak_h:
				peak_h = hh
				peak = Vector3(gx, hh, gz)
	fl.terrain = wt
	# (Same lead-up as the self-test: glide into the mountain, then 16 runs.)
	fl.restart()
	var to_peak := Vector3(peak.x, 0, peak.z).normalized()
	var start := Vector3(peak.x, 0, peak.z) - to_peak * 1500.0
	fl.position_ft = Vector3(start.x, peak_h * 0.4, start.z)
	fl.attitude = Basis(Vector3.UP, fl._fwd_flat.signed_angle_to(to_peak, Vector3.UP))
	fl.velocity = to_peak * 100.0 * MPH
	fl._air_time = 1.0
	_pen(true, 0.001, Vector2.ZERO, Vector2.ZERO)
	for i in 600:
		_step()
	lines.append("after glide: fallen %s on_ground %s" % [fl.fallen, fl.on_ground])
	for k in 8:
		var ang := TAU * k / 8.0
		for turn in [0.0, 0.6]:
			fl.restart()
			var spot := Vector3(peak.x, 0, peak.z) + Vector3(cos(ang), 0, sin(ang)) * 1200.0
			fl.position_ft = Vector3(spot.x, fl._ground_ft(spot) + fl.hips_above_ground_ft, spot.z)
			fl.ground_here_ft = fl._ground_ft(spot)
			fl.velocity = Vector3.ZERO
			fl.on_ground = true
			fl._since_launch = 99.0
			fl._ground_face = ang + PI * 0.5 * k
			fl._takeoff_ready = true
			_pen(true, 0.5, Vector2(turn, 1), Vector2.ZERO)
			for i in 900:
				_step()
				if fl.fallen:
					break
	lines.append("after runs: fallen %s on_ground %s" % [fl.fallen, fl.on_ground])
	for follow in [1.0]:
		fl.slope_pitch_follow = follow
		fl.slope_lean_follow = follow
		var worst_hand_low := 1e9
		var worst_hand_high := -1e9
		var worst_err := 0.0
		for k in 8:
			var ang := TAU * k / 8.0
			for face_k in 4:
				fl.restart()
				var spot := Vector3(peak.x, 0, peak.z) + Vector3(cos(ang), 0, sin(ang)) * 1200.0
				fl.position_ft = Vector3(spot.x, fl._ground_ft(spot) + fl.hips_above_ground_ft, spot.z)
				fl.ground_here_ft = fl._ground_ft(spot)
				fl.velocity = Vector3.ZERO
				fl.on_ground = true
				fl._since_launch = 99.0
				fl._ground_face = ang + PI * 0.5 * face_k
				fl._takeoff_ready = true
				_pen(true, 0.001, Vector2.ZERO, Vector2.ZERO)
				for i in 120:
					fl.velocity = Vector3.ZERO
					fl.position_ft.x = spot.x
					fl.position_ft.z = spot.z
					_step()
				var fwd: Vector3 = Basis(Vector3.UP, fl._ground_face) * fl._fwd_flat
				var rt: Vector3 = fwd.cross(Vector3.UP).normalized()
				var p0: Vector3 = fl.position_ft
				var slope := rad_to_deg(atan2(fl._ground_ft(p0 + fwd * 5.0) - fl._ground_ft(p0 - fwd * 5.0), 10.0))
				var side_slope := rad_to_deg(atan2(fl._ground_ft(p0 - rt * 5.0) - fl._ground_ft(p0 + rt * 5.0), 10.0))
				var sk: Skeleton3D = rig.skeleton
				var gaps := ""
				for stem in ["l_hand", "r_hand"]:
					var b: int = rig._bone_named(stem)
					var hp: Vector3 = (sk.global_transform * sk.get_bone_global_pose(b).origin) / 0.3048
					var g: float = hp.y - fl._ground_ft(hp)
					worst_hand_low = minf(worst_hand_low, g)
					worst_hand_high = maxf(worst_hand_high, g)
					var loc: Vector3 = fl.attitude.inverse() * (hp - fl.position_ft)
					gaps += "%s %.1f (body fwd %+.1f up %+.1f) " % [stem, g, loc.dot(fl._fwd_flat), loc.y]
				var foot := 1e9
				for b in rig.group_bones["legs"]:
					var fp: Vector3 = (sk.global_transform * sk.get_bone_global_pose(b).origin) / 0.3048
					foot = minf(foot, fp.y - fl._ground_ft(fp))
				worst_err = maxf(worst_err, absf(fl.pitch_deg - slope * follow))
				gaps += "[rig ground %.2f run %.2f brake %.2f reach %.2f flap %.3f] " % [rig._ground, rig._run, rig._brake, rig._reach, rig.flap_pressure]
				lines.append("SLOPE follow %.0f spot %d face %d: slope %+.0f side %+.0f | body pitch %+.0f lean %+.0f | %s| foot %.2f %s" % [follow, k, face_k, slope, side_slope, fl.pitch_deg, fl.lean_deg, gaps, foot, "G" if fl.on_ground else "AIR"])
		lines.append("== follow %.0f: hands lowest %.2f ft, highest %.2f ft; worst pitch vs slope %.1f deg" % [follow, worst_hand_low, worst_hand_high, worst_err])
	fl.terrain = null


func _row(i: int, y0: float) -> String:
	var v: Vector3 = fl.velocity
	var path := rad_to_deg(atan2(v.y, Vector2(v.x, v.z).length()))
	var hd := rad_to_deg(asin(clampf(fl._hold_d.y, -1.0, 1.0))) if fl._hold_active else 999.0
	return "[%.2f p%+d hold%+d path%+d lean%+d aoa%+d %dmph ht%+d hdg%03d] " % [(i + 1) / 60.0, int(fl.pitch_deg), int(hd), int(path), int(fl.lean_deg), int(fl.angle_of_attack), int(v.length() / MPH), int(fl.position_ft.y - y0), int(fl.heading_deg)]


func _pen(touching: bool, pressure: float, slide: Vector2, tilt: Vector2) -> void:
	fpen.pen_touching = touching
	fpen.pen_pressure = pressure
	fpen.pen_slide = slide
	fpen.pen_tilt = tilt


func _step() -> void:
	rig._process(1.0 / 60.0)
	fpen._process(1.0 / 60.0)
	fl._process(1.0 / 60.0)
