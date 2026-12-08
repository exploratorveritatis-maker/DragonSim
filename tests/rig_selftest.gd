extends Node3D

# (Loaded only so a mistake in the phone-only scripts shows up here too.)
const _PhoneTiltCheck := preload("res://scripts/phone_tilt.gd")
const _TouchCheck := preload("res://scripts/touch_controls.gd")
const _TargetingCheck := preload("res://scripts/targeting.gd")
const _PoseTestCheck := preload("res://scripts/pose_test.gd")
## Rig and flight self-test
## ---------------------------------------------------------------------------
## Runs the dragon without anyone watching, writes a report to
## res://tests/rig_selftest_report.txt and closes. It is not part of the game.
##
## Part 1 (RIG): poses the rig and measures where his bones end up.
## Part 2 (FLIGHT CHECKLIST): flies him through a fixed set of moves, 1/60 s
## at a time (faster than real time), and checks each result against the
## range it should be in. Every line says PASS or FAIL, the measured number,
## and the range. After any change to the flight, run this and compare: the
## same code gives exactly the same numbers every run.
## ---------------------------------------------------------------------------

var rig: DragonRig
var breath: DragonBreath
var lines: Array[String] = []
# (Part 2) the pen and the flight being tested, and the checklist's tally.
var fpen
var fl
var _checks := 0
var _fails := 0
const MPH := 1.46667   # feet per second in one mph


func _ready() -> void:
	rig = DragonRig.new()
	add_child(rig)
	breath = DragonBreath.new()
	rig.add_child(breath)
	await _frames(2)
	lines.append("RIG:")
	lines.append("poses loaded: %d / %d" % [rig.poses.size(), rig.POSE_NAMES.size()])
	for g in rig.group_bones.keys():
		lines.append("group %s: %d bones" % [g, rig.group_bones[g].size()])
	lines.append("forward %s  up %s  neck joints %d  head %d" % [rig._fwd, rig._up, rig._neck_bones.size(), rig._head])
	var tip_l := rig.find_bone_prefix("l_fingerD_04")
	var tip_r := rig.find_bone_prefix("r_fingerD_04")
	# Wing states: settle for a second each, then measure both wingtips (feet, skeleton space).
	for v in [0.0, 0.9, 1.0, -1.0]:
		rig.wing_left = v
		rig.wing_right = v
		await _seconds(1.0)
		lines.append("wings %5.2f: left tip %s  right tip %s" % [v, _ft(tip_l), _ft(tip_r)])
	# Tuck path from halfway to full: the wing should never spread back out.
	var wf := rig.wing_follow_speed
	rig.wing_follow_speed = 200.0
	var widest := -1e9
	var at90 := 0.0
	var last_out := 0.0
	for i in 11:
		var v := 0.5 + 0.05 * i
		rig.wing_left = v
		await _frames(3)
		var out := -1e9
		for b in rig.group_bones["wing_L"]:
			out = maxf(out, absf((rig.skeleton.get_bone_global_pose(b).origin * _scale() / 0.3048).x))
		if i == 0:
			at90 = out
		widest = maxf(widest, out)
		last_out = out
	lines.append("tuck 0.50 -> 1.00: wing reaches %.1f ft out at 0.50, widest %.1f ft along the way; %.1f ft out at full tuck" % [at90, widest, last_out])
	# Evenness: how far out the wing reaches at each quarter of the tuck.
	var quarter_reach := []
	for v in [0.0, 0.02, 0.05, 0.1, 0.25, 0.5, 0.75, 1.0]:
		rig.wing_left = v
		await _frames(3)
		var o := -1e9
		for b in rig.group_bones["wing_L"]:
			o = maxf(o, absf((rig.skeleton.get_bone_global_pose(b).origin * _scale() / 0.3048).x))
		quarter_reach.append("%.2f: %.1f ft" % [v, o])
	lines.append("tuck reach by quarters (evenness %.2f): %s" % [rig.tuck_evenness, ", ".join(quarter_reach)])
	rig.wing_left = 0.0
	rig.wing_follow_speed = wf
	# Flapping: track the left wingtip for 4 seconds at a light touch and at full pressure.
	rig.wing_left = 0.0
	rig.wing_right = 0.0
	# Roll by folding: right wing folded, left wing reaching out to fully open.
	rig.wing_follow_speed = 200.0
	rig.wing_left = 0.0
	rig.wing_right = 0.0
	await _frames(3)
	var span0 := _ft(tip_l)
	rig.wing_right = 1.0
	rig.wing_extend_left = 1.0
	await _frames(3)
	lines.append("roll by folding: left tip at glide %s, reaching out %s; right (folded) tip %s" % [span0, _ft(tip_l), _ft(tip_r)])
	rig.wing_right = 0.0
	rig.wing_extend_left = 0.0
	# Sweep and twist at the shoulder: sweep forward should move the tips
	# forward (+z), and twisting leading-edge up should lift the wing's front.
	rig.wing_sweep_left = 10.0
	rig.wing_sweep_right = 10.0
	await _frames(3)
	lines.append("sweep forward 10 deg: left tip %s, right tip %s (glide left tip was %s)" % [_ft(tip_l), _ft(tip_r), span0])
	rig.wing_sweep_left = 0.0
	rig.wing_sweep_right = 0.0
	rig.wing_follow_speed = wf
	# Throttle bands: how long one wingbeat takes at each pressure, split into
	# its downstroke and its recovery/pause, worked out from the beat clock.
	for pr in [0.005, 0.01, 0.1, 0.2, 0.4, 0.7, 1.0]:
		if pr < rig.flap_start_pressure:
			lines.append("pressure %.3f: below flap start, gliding (no beats)" % pr)
			continue
		var down_t := 0.0
		var rec_t := 0.0
		const STEPS := 2000
		for k in STEPS:
			var ph := (k + 0.5) / STEPS
			var dt := (1.0 / STEPS) / rig._beat_speed(pr, ph)
			var dn: float = rig._downstroke_amount(ph)
			down_t += dt * dn
			rec_t += dt * (1.0 - dn)
		lines.append("pressure %.3f: one beat takes %.2f s (downstroke %.2f s, recovery and pause %.2f s)" % [pr, down_t + rec_t, down_t, rec_t])
	for pressure in [0.1, 1.0]:
		rig.flap_pressure = pressure
		await _seconds(1.0)   # let the strokes start
		var lo := 1e9
		var hi := -1e9
		var tops := 0
		var prev_v := 0.0
		var last_h := 0.0
		var max_jerk := 0.0
		var max_step := 0.0   # biggest jump in tip height from one frame to the next, ft
		var step_info := ""
		var speed_sum := 0.0
		var n := 0
		var t := 0.0
		var tail_tip := rig.find_bone_prefix("tail_30")
		var tlo := 1e9
		var thi := -1e9
		while t < 4.0:
			await get_tree().process_frame
			var dt := get_process_delta_time()
			t += dt
			var h := (rig.skeleton.get_bone_global_pose(tip_l).origin).dot(rig._up) * _scale() / 0.3048
			if n > 0:
				if absf(h - last_h) > max_step:
					max_step = absf(h - last_h)
					step_info = "at %.2f s, phase %.3f, stroke %.2f, wing %.4f, extend %.3f, dt %.4f" % [t, rig._phase, rig._stroke, rig._wing_l, rig._ext_l, dt]
				var v := (h - last_h) / dt
				if n > 1:
					max_jerk = maxf(max_jerk, absf(v - prev_v))
					if prev_v > 0.0 and v <= 0.0:
						tops += 1
				speed_sum += absf(v)
				prev_v = v
			last_h = h
			lo = minf(lo, h)
			hi = maxf(hi, h)
			var th := (rig.skeleton.get_bone_global_pose(tail_tip).origin).dot(rig._up) * _scale() / 0.3048
			tlo = minf(tlo, th)
			thi = maxf(thi, th)
			n += 1
		lines.append("pressure %.1f: tip swings %.1f to %.1f ft (%.1f ft), %d strokes in 4 s, biggest frame-to-frame speed change %.1f ft/s (average speed %.1f ft/s, biggest single-frame jump %.2f ft %s); tail tip moves %.1f ft up and down" % [pressure, lo, hi, hi - lo, tops, max_jerk, speed_sum / maxf(1, n - 1), max_step, step_info, thi - tlo])
	# Head bob: at full pressure (1 beat per second), compare when the wingtip is
	# highest with when the head is lowest, and check the head moves smoothly.
	rig.flap_pressure = 1.0
	await _seconds(1.5)
	var head_b := rig.find_bone_prefix("head")
	var wing_hs := []
	var head_hs := []
	var times := []
	var snout_lo := 999.0
	var snout_hi := -999.0
	var tt := 0.0
	while tt < 2.0:
		await get_tree().process_frame
		tt += get_process_delta_time()
		wing_hs.append(rig.skeleton.get_bone_global_pose(tip_l).origin.dot(rig._up) * _scale() / 0.3048)
		head_hs.append(rig.skeleton.get_bone_global_pose(head_b).origin.dot(rig._up) * _scale() / 0.3048)
		times.append(tt)
		# Which way the snout points, up or down from level, in degrees.
		var sdir: Vector3 = (rig.skeleton.get_bone_global_pose(head_b).basis * rig._snout_local).normalized()
		var sp := rad_to_deg(asin(clampf(sdir.dot(rig._up), -1.0, 1.0)))
		snout_lo = minf(snout_lo, sp)
		snout_hi = maxf(snout_hi, sp)
	var wi := wing_hs.find(wing_hs.max())
	var hi_ := head_hs.find(head_hs.min())
	var hmax: float = head_hs.max()
	var hmin: float = head_hs.min()
	var worst := 0.0
	for k in range(1, head_hs.size() - 1):
		worst = maxf(worst, absf(head_hs[k + 1] - 2.0 * head_hs[k] + head_hs[k - 1]))
	lines.append("head bob: head moves %.1f ft; lowest head comes %.2f s after highest wingtip; sharpest frame-to-frame bend in its path %.3f ft; snout tips between %.1f and %.1f deg from level (%.1f deg of nod)" % [hmax - hmin, fposmod(times[hi_] - times[wi] + 0.5, 1.0) - 0.5, worst, snout_lo, snout_hi, snout_hi - snout_lo])
	rig.flap_pressure = 0.0
	# Fast-flight beat: compare the wing on the way up and on the way down, at
	# the top of the lazy range (pressure 0.4) and at full pressure.
	var fast_lines := []
	for pr in [0.4, 1.0]:
		rig.flap_pressure = pr
		await _seconds(2.0)
		var up_reach := 0.0
		var up_z := 0.0
		var n_up := 0
		var dn_reach := 0.0
		var dn_z := 0.0
		var n_dn := 0
		var prev_y := 0.0
		var first := true
		var t_s := 0.0
		while t_s < 3.0:
			await get_tree().process_frame
			t_s += get_process_delta_time()
			var tp := rig.skeleton.get_bone_global_pose(tip_l).origin * _scale() / 0.3048
			if not first:
				if tp.y > prev_y:
					up_reach += absf(tp.x); up_z += tp.z; n_up += 1
				else:
					dn_reach += absf(tp.x); dn_z += tp.z; n_dn += 1
			first = false
			prev_y = tp.y
		fast_lines.append("pressure %.1f (fast blend %.2f, body straightness %.2f): wingtip on the way up %.1f ft out, %.1f ft forward; on the way down %.1f ft out, %.1f ft forward" % [pr, rig._fast, rig._spear, up_reach / maxf(1, n_up), up_z / maxf(1, n_up), dn_reach / maxf(1, n_dn), dn_z / maxf(1, n_dn)])
	lines.append("fast beat: " + "; ".join(fast_lines))
	# Mirror check: which sign pattern turns a left-wing bone's move (relative
	# to its rest) into the matching right-wing bone's move, for the static
	# poses; then how far the flying clip's right wing is from the mirrored left.
	var pairs := []
	for bl in rig.group_bones["wing_L"]:
		var nm := rig.skeleton.get_bone_name(bl)
		var want := "r_" + nm.substr(2).get_slice(".", 0)
		for br in rig.group_bones["wing_R"]:
			if rig.skeleton.get_bone_name(br).get_slice(".", 0) == want:
				pairs.append([bl, br])
				break
	var best_pat := Vector3.ONE
	var best_err := 1e9
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var err := 0.0
				for pose_name in ["glide", "tuck90", "flared"]:
					for pr_ in pairs:
						var ql: Quaternion = rig.poses["wing_L_" + pose_name].get(pr_[0], rig.rest_rot[pr_[0]])
						var qr: Quaternion = rig.poses["wing_R_" + pose_name].get(pr_[1], rig.rest_rot[pr_[1]])
						var dl: Quaternion = rig.rest_rot[pr_[0]].inverse() * ql
						var dr: Quaternion = rig.rest_rot[pr_[1]].inverse() * qr
						var m := Quaternion(dl.x * sx, dl.y * sy, dl.z * sz, dl.w)
						err += rad_to_deg(m.angle_to(dr))
				if err < best_err:
					best_err = err
					best_pat = Vector3(sx, sy, sz)
	var npose := maxf(1.0, 3.0 * pairs.size())
	var clip_err := 0.0
	var clip_worst := 0.0
	var clip_worst_name := ""
	for k in 8:
		var cl: Dictionary = rig._clip_wingbeat(rig.group_bones["wing_L"], k / 8.0)
		var cr: Dictionary = rig._clip_wingbeat(rig.group_bones["wing_R"], k / 8.0)
		for pr_ in pairs:
			var dl: Quaternion = rig.rest_rot[pr_[0]].inverse() * cl[pr_[0]]
			var dr: Quaternion = rig.rest_rot[pr_[1]].inverse() * cr[pr_[1]]
			var m := Quaternion(dl.x * best_pat.x, dl.y * best_pat.y, dl.z * best_pat.z, dl.w)
			var e := rad_to_deg(m.angle_to(dr))
			clip_err += e
			if e > clip_worst:
				clip_worst = e
				clip_worst_name = rig.skeleton.get_bone_name(pr_[0])
	lines.append("mirror: %d bone pairs; best sign pattern %s gives %.2f deg average error on the poses; flying clip right vs mirrored left: %.1f deg average, worst %.1f deg (%s)" % [pairs.size(), best_pat, best_err / npose, clip_err / maxf(1.0, 8.0 * pairs.size()), clip_worst, clip_worst_name])
	# Symmetry and clearance: highest/lowest tip on each side, and the closest
	# the two wings' joints come (shoulder area skipped), lazy vs fast.
	for pr2 in [0.1, 1.0]:
		rig.flap_pressure = pr2
		await _seconds(2.0)
		var lhi := -1e9
		var llo := 1e9
		var rhi := -1e9
		var rlo := 1e9
		var close := 1e9
		var close_at := ""
		var t_c := 0.0
		while t_c < 4.0:
			await get_tree().process_frame
			t_c += get_process_delta_time()
			var pl := rig.skeleton.get_bone_global_pose(tip_l).origin * _scale() / 0.3048
			var prr := rig.skeleton.get_bone_global_pose(tip_r).origin * _scale() / 0.3048
			lhi = maxf(lhi, pl.y); llo = minf(llo, pl.y)
			rhi = maxf(rhi, prr.y); rlo = minf(rlo, prr.y)
			for bl in rig.group_bones["wing_L"]:
				if rig._wing_depth.get(bl, 0.0) < 0.25:
					continue
				var a_ := rig.skeleton.get_bone_global_pose(bl).origin
				for br in rig.group_bones["wing_R"]:
					if rig._wing_depth.get(br, 0.0) < 0.25:
						continue
					var d := a_.distance_to(rig.skeleton.get_bone_global_pose(br).origin) * _scale() / 0.3048
					if d < close:
						close = d
						close_at = "%s / %s, phase %.2f, fast-beat shape %.2f, room for %.0f%% of the upstroke fold/sweep" % [rig.skeleton.get_bone_name(bl), rig.skeleton.get_bone_name(br), rig._phase, rig._fast_down, rig._clear_scale * 100.0]
		lines.append("symmetry at pressure %.1f: left tip %.1f to %.1f ft, right tip %.1f to %.1f ft; wings closest %.1f ft (%s)" % [pr2, llo, lhi, rlo, rhi, close, close_at])
	rig.flap_pressure = 0.0
	rig.flap_pressure = 0.0
	# Flapping while tucking: at each tuck amount, flap for 3 s and record how
	# far out the wing reaches on average and how far the tip swings up/down.
	rig.flap_pressure = 0.5
	var ft_lines := []
	for tv in [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]:
		rig.wing_left = tv
		rig.wing_right = tv
		await _seconds(1.0)
		var t_f := 0.0
		var reach_sum := 0.0
		var n_f := 0
		var ylo := 1e9
		var yhi := -1e9
		var gap := 1e9   # closest the two wings come to each other, ft
		var crossed := false
		var any_gap := 1e9   # closest any left-wing joint comes to any right-wing joint, ft
		var any_pair := ""
		while t_f < 3.0:
			await get_tree().process_frame
			t_f += get_process_delta_time()
			var tip := rig.skeleton.get_bone_global_pose(tip_l).origin * _scale() / 0.3048
			reach_sum += absf(tip.x)
			n_f += 1
			ylo = minf(ylo, tip.y)
			yhi = maxf(yhi, tip.y)
			# Both wings beat together (rig.wing_right follows wing_left here),
			# so check how close the tips get and whether they pass each other.
			var tip_r_pos := rig.skeleton.get_bone_global_pose(tip_r).origin * _scale() / 0.3048
			gap = minf(gap, tip.distance_to(tip_r_pos))
			if tip.x < tip_r_pos.x:
				crossed = true
			# Closest any part of the left wing comes to any part of the right.
			# (Skips the shoulder area, which sits on his back and is always close.)
			for bl in rig.group_bones["wing_L"]:
				if rig._wing_depth.get(bl, 0.0) < 0.25:
					continue
				var pl := rig.skeleton.get_bone_global_pose(bl).origin
				for br in rig.group_bones["wing_R"]:
					if rig._wing_depth.get(br, 0.0) < 0.25:
						continue
					var d := pl.distance_to(rig.skeleton.get_bone_global_pose(br).origin) * _scale() / 0.3048
					if d < any_gap:
						any_gap = d
						any_pair = "%s / %s" % [rig.skeleton.get_bone_name(bl), rig.skeleton.get_bone_name(br)]
		ft_lines.append("tuck %.1f: swings %.1f ft, tips come within %.1f ft of each other%s, closest joints %.1f ft (%s)" % [tv, yhi - ylo, gap, " and CROSS" if crossed else "", any_gap, any_pair])
	lines.append("flapping while tucking (pressure 0.5): " + "; ".join(ft_lines))
	rig.flap_pressure = 0.0
	rig.wing_left = 0.0
	rig.wing_right = 0.0
	# Wings first, body follows: tilt the pen fully back and time when the wings
	# work hardest versus when the body gets 90% of the way to nose-up.
	var pen = preload("res://scripts/pen_controls.gd").new()
	pen.rig = rig
	add_child(pen)
	var keep_xform := rig.global_transform
	pen.begin()
	pen.pen_touching = true
	pen.pen_tilt = Vector2(0.0, -1.0)
	var t_pen := 0.0
	var t_wing_peak := -1.0
	var wing_peak := 0.0
	var t_body90 := -1.0
	var body_max := 0.0
	var end_work := 0.0
	while t_pen < 3.0:
		await get_tree().process_frame
		t_pen += get_process_delta_time()
		if pen._wing_pitch_work > wing_peak:
			wing_peak = pen._wing_pitch_work
			t_wing_peak = t_pen
		body_max = maxf(body_max, pen._pitch)
		if t_body90 < 0.0 and pen._pitch >= 0.9 * pen.dragon_max_nose_up:
			t_body90 = t_pen
		end_work = pen._wing_pitch_work
	lines.append("wings first: pen tilted fully back; wings work hardest (%.2f) at %.2f s, body reaches 90%% of nose-up at %.2f s, highest %.1f deg (target %.0f), wings at %.2f after 3 s; left wing twist now %.1f deg" % [wing_peak, t_wing_peak, t_body90, body_max, pen.dragon_max_nose_up, end_work, rig.wing_twist_left])
	pen.queue_free()
	# (The pen still gets this frame's turn before it's gone, and it would tip
	# him again - so wait for it to go, then put him back level. Otherwise
	# everything after this runs with the model tipped at its base.)
	await _frames(2)
	rig.global_transform = keep_xform
	rig.wing_twist_left = 0.0
	rig.wing_twist_right = 0.0
	rig.wing_sweep_left = 0.0
	rig.wing_sweep_right = 0.0
	# Looking: ask for 60 degrees left, then check the snout's actual angle.
	rig.look_yaw_target = 60.0
	await _seconds(1.0)
	var mt := rig.get_mouth_transform()
	var fwd_w := rig.get_forward_world()
	var snout := -mt.basis.z
	var left_w := rig.get_up_world().cross(fwd_w).normalized()
	lines.append("look 60 left: snout is %.1f deg from forward, toward his %s" % [rad_to_deg(fwd_w.angle_to(snout)), "left" if snout.dot(left_w) > 0.0 else "right"])
	var lsh := rig.skeleton.global_transform * rig.skeleton.get_bone_global_pose(rig.find_bone_prefix("l_shoulder")).origin
	lines.append("his left shoulder is on the %s side of his body" % ["left" if (lsh - rig.skeleton.global_position).dot(left_w) > 0.0 else "right"])
	rig.look_yaw_target = 0.0
	# Breath: a 0.1 s tap, then a 1.0 s hold.
	var before := get_tree().current_scene.get_child_count()
	breath.set_button(true)
	await _seconds(0.1)
	breath.set_button(false)
	await _frames(3)
	lines.append("tap 0.1 s: state %s, scene children +%d (fireball spawned?)" % [breath.state, get_tree().current_scene.get_child_count() - before])
	await _seconds(1.0)
	lines.append("after tap: state %s (0 = ready)" % breath.state)
	breath.set_button(true)
	await _seconds(1.0)
	lines.append("holding 1.0 s: held %.2f s, inhale weight %.2f" % [breath.held, rig.breath_inhale_weight])
	breath.set_button(false)
	await _frames(3)
	lines.append("released: state %s, stream %.2f s, jaw %.2f" % [breath.state, breath.stream_total, rig.jaw_open_weight])
	await _seconds(1.2)
	lines.append("after stream: state %s, cooldown left %.2f s" % [breath.state, breath.cooldown_left])
	# --- Part 2: FLIGHT CHECKLIST ------------------------------------------
	# The pen, the rig and the flight are stepped by hand, 1/60 s at a time.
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
	lines.append("")
	lines.append("FLIGHT CHECKLIST (each: PASS/FAIL, measured, [allowed range]):")
	_check_air()
	_check_braking_and_hover()
	_check_landing_and_ground()
	_check_feet_and_rig()
	_check_terrain()
	lines.append("")
	lines.append("%d checks, %d failed." % [_checks, _fails])
	var f := FileAccess.open("res://tests/rig_selftest_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


# =============================================================================
# The checklist, in groups
# =============================================================================

## Steering and speed in the air.
func _check_air() -> void:
	lines.append(" AIR (Hold steering):")
	# Level cruise: lazy flap, pen centered.
	_start_air(50.0)
	_pen(true, 0.01, Vector2.ZERO, Vector2.ZERO)
	_run(5.0)
	_check("Level cruise, lazy flap, 5 s from 50 mph: nose angle", fl.pitch_deg, -2.0, 2.0, "deg")
	_check("Level cruise: climb rate", fl.velocity.y, -2.0, 2.0, "ft/s")
	# Held climb: tilt back half for 1 s, then centered - he holds the climb.
	_start_air(50.0)
	_pen(true, 1.0, Vector2.ZERO, Vector2(0, -0.5))
	_run(1.0)
	var at_release: float = fl.pitch_deg
	_pen(true, 1.0, Vector2.ZERO, Vector2.ZERO)
	_run(4.0)
	_check("Held climb (tilt back half 1 s, centered 4 s, full pressure): nose angle", fl.pitch_deg, 20.0, 32.0, "deg")
	_check("Held climb: drift from where it was let go", fl.pitch_deg - at_release, -3.0, 3.0, "deg")
	# Held dive while gliding.
	_start_air(50.0)
	_pen(true, 0.001, Vector2.ZERO, Vector2(0, 0.5))
	_run(1.0)
	_pen(true, 0.001, Vector2.ZERO, Vector2.ZERO)
	_run(4.0)
	_check("Held dive (tilt forward half 1 s, centered 4 s, gliding): nose angle", fl.pitch_deg, -25.0, -15.0, "deg")
	# No loops: tilt fully back from 80 mph at full pressure, and his nose stops
	# at Max Nose Deg; he never goes over onto his back.
	_start_air(80.0)
	_pen(true, 1.0, Vector2.ZERO, Vector2(0, -1))
	var nose_most := -90.0
	var lowest_up := 1.0
	for i in 60:
		_run(0.1)
		nose_most = maxf(nose_most, fl.pitch_deg)
		lowest_up = minf(lowest_up, (fl.attitude * Vector3.UP).y)
	_check("No loop (tilt fully back 6 s from 80 mph): highest nose angle", nose_most, fl.max_nose_deg - 15.0, fl.max_nose_deg + 3.0, "deg")
	_check("No loop: never on his back (his back's lowest point upward, 0 = on his side)", lowest_up, 0.0, 1.0, "")
	# Steep turn, then let go: he goes back to the angle he held before it.
	_start_air(100.0)
	var head0: float = fl.heading_deg
	var y_turn: float = fl.position_ft.y
	var p_most := 0.0
	_pen(true, 1.0, Vector2.ZERO, Vector2(-1, 0))
	for i in 210:
		_step()
		p_most = maxf(p_most, absf(fl.pitch_deg))
	_check("Steep left turn (full tilt 3.5 s, 100 mph, full pressure): most nose up/down", p_most, 0.0, 6.0, "deg")
	_check("Steep left turn: height gained or lost", fl.position_ft.y - y_turn, -40.0, 40.0, "ft")
	_pen(true, 1.0, Vector2.ZERO, Vector2.ZERO)
	_run(4.0)
	_check("Steep left turn 3.5 s at 100 mph, then let go: nose angle", fl.pitch_deg, -3.0, 3.0, "deg")
	_check("Steep left turn: heading changed by", absf(wrapf(fl.heading_deg - head0, -180.0, 180.0)), 90.0, 180.0, "deg")
	# Acceleration: full pressure, level, from 50 mph.
	_start_air(50.0)
	_pen(true, 1.0, Vector2.ZERO, Vector2.ZERO)
	var t105 := 99.0
	for i in 1800:
		_step()
		if fl.velocity.length() / MPH >= 105.0:
			t105 = (i + 1) / 60.0
			break
	_check("Acceleration, full pressure: 50 to 105 mph in", t105, 6.0, 12.0, "s")


## Braking to a stop, and hanging in the air (the hover).
func _check_braking_and_hover() -> void:
	lines.append(" BRAKING AND HOVER:")
	# Slide fully back from 50 mph for 12 s: when he's down to 2 mph, how far
	# he ever went backwards, and his average climb over the last 5 s.
	# [pressure, (time range), (average climb range)]
	for c in [[0.001, 2.0, 6.0, -8.0, -3.0], [0.01, 1.5, 5.0, -1.5, 1.5], [0.3, 1.5, 5.0, 15.0, 32.0]]:
		_start_air(50.0)
		_pen(true, c[0], Vector2(0, -1), Vector2.ZERO)
		var t_stop := 99.0
		var back := 0.0
		var y7 := 0.0
		for i in 720:
			_step()
			var flat: float = Vector2(fl.velocity.x, fl.velocity.z).length() / MPH
			if t_stop > 90.0 and flat < 2.0:
				t_stop = (i + 1) / 60.0
			back = maxf(back, -fl.velocity.dot(fl._fwd_flat) / MPH)
			if i == 419:
				y7 = fl.position_ft.y
		var climb: float = (fl.position_ft.y - y7) / 5.0
		var tag := "Brake from 50 mph, pressure %.3f:" % c[0]
		_check(tag + " down to 2 mph in", t_stop, c[1], c[2], "s")
		_check(tag + " average climb after stopping", climb, c[3], c[4], "ft/s")
		_check(tag + " most it went backwards", back, 0.0, 7.0, "mph")
	# Hanging still from a standstill, slide held back (the hover stroke):
	# average climb over the last 6 of 12 s, and (when holding) how far he
	# bobs up and down with each wingbeat.
	for c in [[-1.0, -1.5, 1.5], [0.001, -8.0, -4.0], [0.01, -1.5, 1.5], [0.2, 10.0, 20.0], [0.5, 30.0, 45.0]]:
		fl.restart()
		fl.velocity = Vector3.ZERO
		_pen(c[0] >= 0.0, maxf(c[0], 0.0), Vector2(0, -1), Vector2.ZERO)
		var lo := 1e9
		var hi := -1e9
		var y6 := 0.0
		for i in 720:
			_step()
			if i == 359:
				y6 = fl.position_ft.y
			if i >= 360:
				lo = minf(lo, fl.position_ft.y)
				hi = maxf(hi, fl.position_ft.y)
		var avg: float = (fl.position_ft.y - y6) / 6.0
		var tag2 := "Hover from a standstill, %s:" % ("pen lifted" if c[0] < 0.0 else "pressure %.3f" % c[0])
		_check(tag2 + " average climb", avg, c[1], c[2], "ft/s")
		if c[0] == 0.01:
			_check(tag2 + " bob (top to bottom)", hi - lo, 2.0, 10.0, "ft")
	# A held climb, a brake into a hover, then the slide let go: he goes
	# back to the climb angle he was holding.
	_start_air(50.0)
	_pen(true, 0.3, Vector2.ZERO, Vector2(0, -1))
	_run(0.6)
	_pen(true, 0.3, Vector2.ZERO, Vector2.ZERO)
	_run(1.0)
	var held: float = fl.pitch_deg
	_pen(true, 0.3, Vector2(0, -1), Vector2.ZERO)
	_run(2.0)
	_pen(true, 0.3, Vector2.ZERO, Vector2.ZERO)
	_run(4.0)
	_check("Brake into a hover, then let the slide go: back to the held climb (held %+.0f)" % held, fl.pitch_deg - held, -6.0, 6.0, "deg")


## Landing, running, and taking off.
func _check_landing_and_ground() -> void:
	lines.append(" LANDING AND GROUND:")
	# Glide in at 30 mph from 30 ft, brake below 20 ft, under 0.01.
	for spd in [30.0, 50.0]:
		_start_air(spd)
		fl.position_ft.y = fl.ground_height_ft + fl.hips_above_ground_ft + 30.0
		fl.height_above_ground_ft = 30.0
		fl.spin = Vector3.ZERO
		fl._air_time = 1.0
		fpen.on_ground = false
		fpen._slide_held_off = false
		_pen(true, 0.001, Vector2.ZERO, Vector2.ZERO)
		var landed := false
		for i in 1500:
			if fl.height_above_ground_ft < 20.0:
				fpen.pen_slide = Vector2(0, -1)
			_step()
			if fl.on_ground:
				landed = true
				break
		_check("Glide in at %d mph, brake below 20 ft: landed" % int(spd), 1.0 if landed else 0.0, 1.0, 1.0, "(1 = yes)")
		_check("  ...soft (1 = soft, 0 = rough/hard: %s)" % fl.last_landing, 1.0 if fl.last_landing == "soft" else 0.0, 1.0, 1.0, "")
		_check("  ...coming down at", fl.last_touchdown_fps, 0.0, 12.0, "ft/s")
	# Running.
	_start_ground()
	_pen(true, 0.001, Vector2(0, 1), Vector2.ZERO)
	_run(3.0)
	_check("Run 3 s (slide forward): speed", fl.velocity.length() / MPH, 25.0, 31.0, "mph")
	_pen(true, 0.5, Vector2(0, 1), Vector2.ZERO)
	_run(3.0)
	_check("Running at 0.5 (under take-off pressure): still on his feet", 1.0 if fl.on_ground else 0.0, 1.0, 1.0, "(1 = yes)")
	# Whip turn: running, slide fully back and fully to one side.
	_start_ground()
	_pen(true, 0.001, Vector2(0, 1), Vector2.ZERO)
	_run(3.0)
	var face0: float = fl._ground_face
	_pen(true, 0.001, Vector2(1, -1), Vector2.ZERO)
	_run(0.5)
	_check("Whip turn (running, slide fully back and right 0.5 s): turned", rad_to_deg(face0 - fl._ground_face), 150.0, 210.0, "deg")
	_check("  ...speed kept through it (hairpin)", fl.velocity.length() / MPH, 25.0, 31.0, "mph")
	_check("  ...his body follows his feet (body vs feet)", absf(wrapf(fl.heading_deg - fposmod(-rad_to_deg(fl._ground_face), 360.0), -180.0, 180.0)), 0.0, 45.0, "deg")
	_start_ground()
	_pen(true, 0.001, Vector2(0, 1), Vector2.ZERO)
	_run(3.0)
	face0 = fl._ground_face
	_pen(true, 0.001, Vector2(1, 1), Vector2.ZERO)
	_run(0.5)
	_check("Plain run turn (slide forward and fully right 0.5 s): turned", rad_to_deg(face0 - fl._ground_face), 45.0, 75.0, "deg")
	# Running take-off at 0.7, then 0.3 with the pen centered.
	_start_ground()
	_pen(true, 0.001, Vector2(0, 1), Vector2.ZERO)
	_run(3.0)
	_pen(true, 0.7, Vector2.ZERO, Vector2.ZERO)
	_run(2.0)
	_check("Running take-off at 0.7: in the air", 0.0 if fl.on_ground else 1.0, 1.0, 1.0, "(1 = yes)")
	_pen(true, 0.3, Vector2.ZERO, Vector2.ZERO)
	_run(5.0)
	_check("  ...5 s later at 0.3, pen centered: nose angle", fl.pitch_deg, -3.0, 3.0, "deg")
	# Standing take-off at 0.7 (straight up), then 0.3.
	_start_ground()
	_pen(true, 0.001, Vector2.ZERO, Vector2.ZERO)
	_run(1.0)
	_pen(true, 0.7, Vector2.ZERO, Vector2.ZERO)
	_run(1.0)
	_check("Standing take-off at 0.7: height after 1 s", fl.height_above_ground_ft, 3.0, 200.0, "ft")
	_pen(true, 0.3, Vector2.ZERO, Vector2.ZERO)
	_run(6.0)
	_check("  ...6 s later at 0.3, pen centered: nose angle", fl.pitch_deg, -3.0, 3.0, "deg")


## His feet on the ground, and his pose after he's been on it.
func _check_feet_and_rig() -> void:
	lines.append(" FEET AND POSE:")
	# How far above the ground his lowest foot joint is (the sole is Foot
	# Sole Ft below it, so it should equal that).
	for running in [false, true]:
		_start_ground()
		_pen(true, 0.001, Vector2(0, 1) if running else Vector2.ZERO, Vector2.ZERO)
		_run(4.0)
		var lo := 1e9
		var hi := -1e9
		for i in 180:
			_step()
			var g := _lowest_foot_gap()
			lo = minf(lo, g)
			hi = maxf(hi, g)
		var what := "running" if running else "standing"
		_check("Feet, %s: lowest foot joint above the ground (lowest)" % what, lo, fl.foot_sole_ft - 0.05, fl.foot_sole_ft + 0.05, "ft")
		_check("Feet, %s: lowest foot joint above the ground (highest)" % what, hi, fl.foot_sole_ft - 0.05, fl.foot_sole_ft + 0.05, "ft")
	# After a take-off, every bone should be back as it was before he ever
	# touched the ground (gliding, so the wingbeat doesn't differ).
	fl.restart()
	for b in rig.skeleton.get_bone_count():
		rig.skeleton.set_bone_pose_rotation(b, rig.rest_rot[b])
	_pen(true, 0.001, Vector2.ZERO, Vector2.ZERO)
	_run(4.0)
	var before: Array[Quaternion] = []
	for b in rig.skeleton.get_bone_count():
		before.append(rig.skeleton.get_bone_pose_rotation(b))
	_start_ground()
	_pen(true, 0.001, Vector2(0, 1), Vector2.ZERO)
	_run(3.0)
	_pen(true, 0.7, Vector2.ZERO, Vector2.ZERO)
	_run(1.0)
	fl.position_ft.y += 800.0
	fl.velocity = fl._fwd_flat * 50.0 * MPH
	_pen(true, 0.001, Vector2.ZERO, Vector2.ZERO)
	_run(6.0)
	var differ := 0
	var worst := ""
	for b in rig.skeleton.get_bone_count():
		var d := rad_to_deg(before[b].angle_to(rig.skeleton.get_bone_pose_rotation(b)))
		if d > 1.0:
			differ += 1
			if worst == "":
				worst = " (e.g. %s %.0f deg)" % [rig.skeleton.get_bone_name(b), d]
	_check("After running and taking off: bones not back to their flying pose" + worst, float(differ), 0.0, 0.0, "")


## The Terrain3D land: flying into a mountain, and running on rough ground.
func _check_terrain() -> void:
	lines.append(" TERRAIN:")
	var wt = preload("res://scripts/world_terrain.gd").new()
	add_child(wt)
	wt.build(null)
	if not wt.has_terrain():
		_check("Terrain3D add-on loaded", 0.0, 1.0, 1.0, "(1 = yes)")
		return
	# Find the highest peak.
	var peak := Vector3.ZERO
	var peak_h := -1.0
	for gx in range(-13000, 13001, 500):
		for gz in range(-13000, 13001, 500):
			var hh: float = wt.height_ft_at(Vector3(gx, 0, gz))
			if hh > peak_h:
				peak_h = hh
				peak = Vector3(gx, hh, gz)
	fl.terrain = wt
	# Glide level at 100 mph into the mountainside: he must stop at it, never
	# pass through it.
	fl.restart()
	var to_peak := Vector3(peak.x, 0, peak.z).normalized()
	var start := Vector3(peak.x, 0, peak.z) - to_peak * 1500.0
	fl.position_ft = Vector3(start.x, peak_h * 0.4, start.z)
	fl.attitude = Basis(Vector3.UP, fl._fwd_flat.signed_angle_to(to_peak, Vector3.UP))
	fl.velocity = to_peak * 100.0 * MPH
	fl._air_time = 1.0
	_pen(true, 0.001, Vector2.ZERO, Vector2.ZERO)
	var lowest := 1e9
	for i in 600:
		_step()
		lowest = minf(lowest, fl.position_ft.y - fl.ground_here_ft - fl.hips_above_ground_ft)
	_check("Into the mountain at 100 mph: lowest clearance (never below 0)", lowest, -0.5, 1e6, "ft")
	# Running on the mountains: 8 spots around the peak, straight and
	# turning, under take-off pressure. He should never leave the ground or
	# fall (the mountains have no real cliffs).
	var air := 0
	var falls := 0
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
					falls += 1
					break
				if not fl.on_ground:
					air += 1
	_check("Running on the mountains (16 runs of 15 s): falls", float(falls), 0.0, 0.0, "")
	_check("Running on the mountains: frames off the ground", float(air), 0.0, 0.0, "")
	# Standing on the mountainside: 8 spots, facing 4 ways each. His body
	# should lie along the slope: his nose tipped as steeply as the ground
	# ahead (measured over 10 ft), and his wing-hands resting on the ground
	# (on flat ground they're 0.4 to 0.6 ft up) - not buried in an uphill
	# slope or hanging in the air over a downhill one.
	var worst_tip := 0.0
	var hand_low := 1e9
	var hand_high := -1e9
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
			# (Held in place: on slopes steeper than about 21 degrees he slides
			# downhill, standing or not, and the running pose would swing his
			# hands. This checks how his body lies on the slope.)
			for i in 120:
				fl.velocity = Vector3.ZERO
				fl.position_ft.x = spot.x
				fl.position_ft.z = spot.z
				_step()
			var ahead: Vector3 = Basis(Vector3.UP, fl._ground_face) * fl._fwd_flat
			var p0: Vector3 = fl.position_ft
			var slope := rad_to_deg(atan2(fl._ground_ft(p0 + ahead * 5.0) - fl._ground_ft(p0 - ahead * 5.0), 10.0))
			worst_tip = maxf(worst_tip, absf(fl.pitch_deg - slope))
			var sk: Skeleton3D = rig.skeleton
			for stem in ["l_hand", "r_hand"]:
				var hp: Vector3 = (sk.global_transform * sk.get_bone_global_pose(rig._bone_named(stem)).origin) / 0.3048
				var gap: float = hp.y - fl._ground_ft(hp)
				hand_low = minf(hand_low, gap)
				hand_high = maxf(hand_high, gap)
	_check("Standing on slopes (32 spots up to 55 deg, held in place): body vs ground slope", worst_tip, 0.0, 8.0, "deg")
	_check("Standing on slopes: lowest wing-hand above the ground", hand_low, -0.5, 1e6, "ft")
	_check("Standing on slopes: highest wing-hand above the ground", hand_high, -1e6, 2.5, "ft")
	fl.terrain = null


# =============================================================================
# Helpers
# =============================================================================

## Records one check: PASS when lo <= value <= hi.
func _check(what: String, value: float, lo: float, hi: float, unit: String) -> void:
	_checks += 1
	var ok := value >= lo and value <= hi
	if not ok:
		_fails += 1
	var hi_txt := "any" if hi > 1e5 else "%.2f" % hi
	lines.append("  %s  %s: %.2f %s  [%.2f .. %s]" % ["PASS" if ok else "FAIL", what, value, unit, lo, hi_txt])


## Sets the pen: touching, pressure, slide and tilt.
func _pen(touching: bool, pressure: float, slide: Vector2, tilt: Vector2) -> void:
	fpen.pen_touching = touching
	fpen.pen_pressure = pressure
	fpen.pen_slide = slide
	fpen.pen_tilt = tilt


## One 1/60 s step: the rig poses him, the pen is read, then the flight.
func _step() -> void:
	rig._process(1.0 / 60.0)
	fpen._process(1.0 / 60.0)
	fl._process(1.0 / 60.0)


## Steps for this many seconds.
func _run(secs: float) -> void:
	for i in int(round(secs * 60.0)):
		_step()


## Starts him in the air (1500 ft up), level, at this speed.
func _start_air(mph: float) -> void:
	fl.restart()
	fl.velocity = fl._fwd_flat * mph * MPH


## Starts him standing on flat ground, facing his start direction.
func _start_ground() -> void:
	fl.restart()
	fl.position_ft.y = fl.ground_height_ft + fl.hips_above_ground_ft
	fl.velocity = Vector3.ZERO
	fl.spin = Vector3.ZERO
	fl.on_ground = true
	fl._ground_face = 0.0
	fl._takeoff_ready = true


## How far above the ground (under each foot) his lowest leg joint is, in feet.
func _lowest_foot_gap() -> float:
	var low := 1e9
	for b in rig.group_bones["legs"]:
		var p: Vector3 = (rig.skeleton.global_transform * rig.skeleton.get_bone_global_pose(b).origin) / 0.3048
		low = minf(low, p.y - fl._ground_ft(p))
	return low





func _scale() -> float:
	return rig.skeleton.global_transform.basis.get_scale().x



func _ft(bone: int) -> String:
	var p := rig.skeleton.get_bone_global_pose(bone).origin * _scale() / 0.3048
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]



func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame



func _seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout
